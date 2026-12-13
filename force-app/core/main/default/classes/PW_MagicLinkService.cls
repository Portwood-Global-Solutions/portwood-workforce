/**
 * Magic-link sign-in for small org mode.
 *
 * 1. `requestLink(email, ip)`: makes a one-time link value and an 8-digit code, stores only their
 *    digests in a `PW_Login_Challenge__c` that expires in 15 minutes, retires any older open
 *    challenge for the address, and queues the email. Known and unknown addresses get the same
 *    answer in the same time, with the same database work: an unknown address gets a challenge
 *    with no Contact, which can never sign in, and queues no job (red team RT-12, RT-13), so a
 *    made-up address costs the org no async Apex. Once the org's Sign-In Emails per Day are used
 *    up, no challenge is made and no email is queued for anyone, and the codes and links already
 *    sent keep working (RT-11, note R3).
 * 2. `exchangeLink(linkValue, device)` or `exchangeCode(email, code, device)`: turns an open
 *    challenge into a 30-day `PW_Portal_Session__c` and returns the session value once. Only its
 *    digest is stored. A code is checked only against the address's newest challenge; a wrong code
 *    counts against it and five wrong codes lock it. A code that is not 8 digits is a wrong code,
 *    counted the same way and answered the same (IDN-009). The session is bound to the Contact
 *    and its email address, so it stops working if either changes.
 * 3. `signOut(sessionValue)`, `revokeSessions(ids)`, `revokeForContacts(ids)`: end sessions.
 *
 * Rate limits (red team RT-01, RT-07, RT-10, RT-11, RT-14, RT-15, RT-17; counted by `PW_SignInLimits`):
 * sign-in requests per address (5 per 15 minutes, 10 a day) and per network (30 per 15 minutes);
 * code checks per address (10 per 15 minutes, 30 a day) and per network (30 per 15 minutes); and,
 * for the whole org, Sign-In Emails per Day and Wrong Codes per 15 Minutes from Portwood Settings.
 * Past the wrong-code limit, codes are off for everyone until the window ends while links keep
 * working. The org's two limits are counted late, the emails as the request's last step and a
 * wrong code just before the code is compared, so sign-in requests across the org do not wait for
 * each other, and every code compared is counted. The network is the caller's IP address as the platform reports it
 * (`RestContext.request.remoteAddress`), an IPv6 address counted per /64, and a request with no
 * address shares one count with every other such request.
 *
 * Exchanges return a SessionResult instead of throwing for a wrong link or code. A controller must
 * return that result to the client as-is and must not turn a failed result into an exception:
 * an exception rolls back the transaction, which would also roll back the wrong-attempt count.
 */
public inherited sharing class PW_MagicLinkService {
    /** Minutes a link and code stay valid. */
    public static final Integer CHALLENGE_MINUTES = 15;
    /** Days a portal session stays valid. */
    public static final Integer SESSION_DAYS = 30;
    /** Digits in the sign-in code. */
    public static final Integer CODE_DIGITS = 8;
    /** Wrong codes allowed before a challenge locks. */
    public static final Integer MAX_CODE_ATTEMPTS = 5;
    /** Sign-in requests allowed per email address per window. */
    public static final Integer EMAIL_REQUESTS_PER_WINDOW = 5;
    /** Sign-in requests allowed per IP address per window. */
    public static final Integer IP_REQUESTS_PER_WINDOW = 30;
    /** Sign-in requests allowed per email address per day. */
    public static final Integer EMAIL_REQUESTS_PER_DAY = 10;
    /** Code checks allowed per email address per window, across all its challenges. */
    public static final Integer CODE_CHECKS_PER_WINDOW = 10;
    /** Code checks allowed per IP address (or IPv6 /64) per window, across all addresses. */
    public static final Integer CODE_CHECKS_PER_IP_PER_WINDOW = 30;
    /** Code checks allowed per email address per day, so a new window never resets the count. */
    public static final Integer CODE_CHECKS_PER_DAY = 30;
    /** Length of a rate-limit window in seconds. */
    public static final Integer WINDOW_SECONDS = 900;
    /** Length of a day-long rate-limit window in seconds. */
    public static final Integer DAY_SECONDS = 86400;
    /** Portal path that reads the link value from the URL fragment and calls exchangeLink. */
    public static final String SIGN_IN_PATH = '/sign-in';
    /** URL fragment name for the link value. A fragment is never sent to a server or a referrer. */
    public static final String LINK_FRAGMENT = 'link';

    private static final Integer MAX_EMAIL_LENGTH = 254;
    private static final Integer MAX_DEVICE_LABEL_LENGTH = 80;
    private static final String EMAIL_FORMAT = '[^@\\s]+@[^@\\s]+\\.[^@\\s]+';
    private static final String CODE_FORMAT = '[0-9]{' + CODE_DIGITS + '}';

    // Queuing the email job, with saving it when the request commits, adds about 18 ms to the
    // answer, measured end to end through the site (red team RT-13: 120 known and 120 unknown
    // addresses in random order, three runs; with this wait the medians differ by -4, -4, and +4
    // ms, each within its 95% interval of 0). Every other step is the same for both, so a
    // request that queues no email waits this long instead.
    private static final Integer NO_EMAIL_WAIT_MS = 18;

    @TestVisible
    private static String portalUrlOverride;

    /**
     * Starts a sign-in: stores a challenge and queues the email with the link and code. The result
     * is the same whether or not the address belongs to a volunteer.
     * @param email the address the visitor typed
     * @param sourceIp the request's IP address as the platform reports it (never a value the
     *   client sent), used only when `RestContext` has none; with neither, the request shares
     *   one per-network count with every other request that has no address
     * @return the same RequestResult for every valid address
     * @throws PW_Exception.ValidationException when the address is not an email address
     * @throws PW_Exception.RateLimitedException when the address or IP address asked too often
     */
    public static RequestResult requestLink(String email, String sourceIp) {
        String normalized = PW_Digest.normalizeEmail(email);
        if (!isEmail(normalized)) {
            throw PW_Exception.validation('PW_Error_Email_Format', 'The email address is not valid');
        }
        String emailDigest = PW_Digest.sha256Hex(normalized);
        Id contactId = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ normalized }).get(normalized);
        PW_SharedLimit orgEmails = PW_SignInLimits.countRequest(emailDigest, sourceIp, contactId);
        startChallenge(contactId, emailDigest);
        // The org's daily emails are counted last, so the org's rows are locked only as the request
        // ends (red team RT-15). Past them, everything since countRequest is undone: no challenge
        // and no email, and the codes and links already sent stay open.
        PW_SignInLimits.countOrgEmail(orgEmails);
        return new RequestResult();
    }

    // Every request does the same database work here. An unknown address gets a challenge with no
    // Contact, which can never sign in, and no email; it waits about as long as queuing the email
    // takes instead.
    private static void startChallenge(Id contactId, String emailDigest) {
        List<PW_Login_Challenge__c> changed = PW_LoginChallengeDomain.retire(
            PW_IdentitySystem.openChallengesByEmailDigest(new Set<String>{ emailDigest })
        );
        PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(contactId, emailDigest);
        changed.add(issued.challenge);
        PW_IdentitySystem.saveChallenges(changed);
        if (contactId == null) {
            waitAsLongAsAnEmail();
            return;
        }
        System.enqueueJob(
            new PW_MagicLinkEmailJob(
                new List<PW_MagicLinkEmailJob.Delivery>{
                    new PW_MagicLinkEmailJob.Delivery(contactId, emailDigest, issued)
                }
            )
        );
    }

    /**
     * Signs in with the one-time link value from the email.
     * @param linkValue the value from the link's URL fragment
     * @param deviceLabel a short description of the device, shown to staff and the volunteer
     * @return a successful SessionResult with the session value, or an unsuccessful one
     */
    public static SessionResult exchangeLink(String linkValue, String deviceLabel) {
        if (!PW_Digest.isUrlValue(linkValue)) {
            return new SessionResult();
        }
        String digest = PW_Digest.sha256Hex(linkValue);
        PW_Login_Challenge__c match = PW_LoginChallengeDomain.matchLink(
            PW_IdentitySystem.openChallengesByLinkDigest(new Set<String>{ digest }),
            digest
        );
        return consume(match, deviceLabel);
    }

    /**
     * Signs in with the email address and the 8-digit code from the email. The code is checked
     * only against the address's newest open challenge, and a wrong code counts against that
     * challenge. A code that is not 8 digits (another length, a letter, blank) is a wrong code:
     * it is counted against the address, the network, the org, and the challenge, and gets the
     * same answer, so its format tells a caller nothing more (IDN-009). The result must be
     * returned, not thrown, so that count is saved. Checks are limited per address and per
     * network, the network read from the request by `PW_SourceNetwork` (never from a value the
     * client sends).
     * @param email the address the code was sent to
     * @param code the 8-digit code
     * @param deviceLabel a short description of the device
     * @return a successful SessionResult with the session value, or an unsuccessful one
     * @throws PW_Exception.RateLimitedException when the address or network checked too many codes,
     *   or the whole org sent too many wrong codes in this window
     */
    public static SessionResult exchangeCode(String email, String code, String deviceLabel) {
        String normalized = PW_Digest.normalizeEmail(email);
        if (!isEmail(normalized)) {
            return new SessionResult();
        }
        String emailDigest = PW_Digest.sha256Hex(normalized);
        // Past the org's wrong codes, the check is refused here, before its code is looked at.
        PW_SharedLimit orgWrongCodes = PW_SignInLimits.countCodeCheck(emailDigest);
        return consume(checkCode(orgWrongCodes, emailDigest, code), deviceLabel);
    }

    /**
     * Checks a code against the address's newest open challenge, once `countCodeCheck` let the
     * check through. The check counts as a wrong code across the org just before the code is
     * compared, so as the org's limit fills, a check it refuses never has its code compared, and
     * every code compared is counted (red team RT-17). The org's rows are locked only from then
     * on (RT-15). A wrong code counts against the challenge; a right code takes the org's count
     * back, before the session is made.
     * @param orgWrongCodes what `countCodeCheck` returned
     * @param emailDigest the digest of the normalized address
     * @param code the code as typed; one that is not 8 digits matches nothing
     * @return the challenge the code opens, or null
     * @throws PW_Exception.RateLimitedException when the whole org sent too many wrong codes
     */
    @TestVisible
    private static PW_Login_Challenge__c checkCode(PW_SharedLimit orgWrongCodes, String emailDigest, String code) {
        List<PW_Login_Challenge__c> open = PW_IdentitySystem.openChallengesByEmailDigest(
            new Set<String>{ emailDigest }
        );
        PW_Login_Challenge__c newest = PW_LoginChallengeDomain.newest(open);
        List<PW_Login_Challenge__c> answered = newest == null
            ? new List<PW_Login_Challenge__c>()
            : new List<PW_Login_Challenge__c>{ newest };
        PW_SignInLimits.countWrongCode(orgWrongCodes);
        PW_Login_Challenge__c match = code != null && Pattern.matches(CODE_FORMAT, code)
            ? PW_LoginChallengeDomain.matchCode(answered, PW_LoginChallengeDomain.codeDigest(emailDigest, code))
            : null;
        if (match == null) {
            PW_IdentitySystem.updateChallenges(PW_LoginChallengeDomain.countWrongCode(answered));
            PW_SignInLimits.codeWasWrong(orgWrongCodes);
        } else {
            PW_SignInLimits.codeWasRight(orgWrongCodes);
        }
        return match;
    }

    /**
     * Ends the session a volunteer is signed in with. Unknown or malformed values do nothing.
     * @param sessionValue the session value the client holds
     * @return the number of sessions revoked (0 or 1)
     */
    public static Integer signOut(String sessionValue) {
        if (!PW_Digest.isUrlValue(sessionValue)) {
            return 0;
        }
        return PW_IdentitySystem.revokeByDigest(new Set<String>{ PW_Digest.sha256Hex(sessionValue) });
    }

    /**
     * Staff action: revokes sessions by Id. The sessions are read in user mode, so only a user who
     * may see them (today, Portwood Admin) revokes them; then only Revoked is set, in system mode,
     * because no permission set may edit sessions (red team RT-04).
     * @param sessionIds the sessions to revoke
     * @return the number of sessions revoked
     */
    public static Integer revokeSessions(Set<Id> sessionIds) {
        return revoke(new PW_PortalSessionSelector().selectActiveById(sessionIds));
    }

    /**
     * Staff action: revokes every active session for these Contacts, read in user mode as in
     * `revokeSessions`.
     * @param contactIds the volunteers' Contacts
     * @return the number of sessions revoked
     */
    public static Integer revokeForContacts(Set<Id> contactIds) {
        return revoke(new PW_PortalSessionSelector().selectActiveByContactId(contactIds));
    }

    /**
     * The sign-in URL for a link value: the portal address, the sign-in path, and the value in the
     * URL fragment.
     * @param linkValue the one-time link value
     * @return the URL to put in the email, or null when the portal address is not known
     */
    public static String signInUrl(String linkValue) {
        String base = portalBaseUrl();
        if (base == null || String.isBlank(base)) {
            return null;
        }
        return base.removeEnd('/') + SIGN_IN_PATH + '#' + LINK_FRAGMENT + '=' + linkValue;
    }

    /**
     * The portal's address, as `PW_PortalAddress` gives it: Portal Address when it is on one of
     * the org's own site domains, else the active portal site's secure address.
     * @return the https address, or null when there is none
     */
    public static String portalBaseUrl() {
        return portalUrlOverride != null ? portalUrlOverride : PW_PortalAddress.baseUrl();
    }

    private static void waitAsLongAsAnEmail() {
        Long until = System.currentTimeMillis() + NO_EMAIL_WAIT_MS;
        Integer spins = 0;
        while (System.currentTimeMillis() < until) {
            spins++;
        }
    }

    private static Integer revoke(List<PW_Portal_Session__c> sessions) {
        return PW_IdentitySystem.revokeSessionsById(new Map<Id, PW_Portal_Session__c>(sessions).keySet());
    }

    private static SessionResult consume(PW_Login_Challenge__c match, String deviceLabel) {
        if (match == null || match.PW_Contact__c == null) {
            return new SessionResult();
        }
        match.PW_Consumed__c = true;
        PW_IdentitySystem.updateChallenges(new List<PW_Login_Challenge__c>{ match });
        if (!PW_LoginChallengeDomain.matchesContactEmail(match)) {
            // The Contact's address changed after the challenge was opened (red team RT-02).
            return new SessionResult();
        }
        return issueSession(match, deviceLabel);
    }

    private static SessionResult issueSession(PW_Login_Challenge__c match, String deviceLabel) {
        String sessionValue = PW_Digest.randomUrlValue();
        Datetime now = Datetime.now();
        PW_Portal_Session__c session = new PW_Portal_Session__c(
            PW_Contact__c = match.PW_Contact__c,
            PW_Issued_Contact_Id__c = match.PW_Contact__c,
            PW_Email_Digest__c = match.PW_Email_Digest__c,
            PW_Session_Digest__c = PW_Digest.sha256Hex(sessionValue),
            PW_Expires_At__c = now.addDays(SESSION_DAYS),
            PW_Mode__c = PW_Identity.MODE_MAGIC_LINK,
            PW_Device_Label__c = cleanLabel(deviceLabel),
            PW_Last_Used_At__c = now,
            PW_Revoked__c = false
        );
        PW_IdentitySystem.insertSessions(new List<PW_Portal_Session__c>{ session });
        SessionResult result = new SessionResult();
        result.success = true;
        result.sessionValue = sessionValue;
        result.expiresAt = session.PW_Expires_At__c;
        return result;
    }

    private static Boolean isEmail(String normalized) {
        return String.isNotBlank(normalized) &&
            normalized.length() <= MAX_EMAIL_LENGTH &&
            Pattern.matches(EMAIL_FORMAT, normalized);
    }

    private static String cleanLabel(String deviceLabel) {
        if (String.isBlank(deviceLabel)) {
            return null;
        }
        return deviceLabel.replaceAll('\\p{Cntrl}', ' ').normalizeSpace().abbreviate(MAX_DEVICE_LABEL_LENGTH);
    }

    /**
     * What a sign-in request returns: the same for every valid address.
     */
    public inherited sharing class RequestResult {
        /** Minutes the link and code stay valid. */
        @AuraEnabled
        public Integer expiresInMinutes = CHALLENGE_MINUTES;
        /** Digits in the code. */
        @AuraEnabled
        public Integer codeDigits = CODE_DIGITS;
    }

    /**
     * What an exchange returns. The session value appears only on success and only once.
     */
    public inherited sharing class SessionResult {
        /** True when a session was issued. */
        @AuraEnabled
        public Boolean success = false;
        /** The session value to send with every portal request. Null on failure. */
        @AuraEnabled
        public String sessionValue;
        /** When the session expires. Null on failure. */
        @AuraEnabled
        public Datetime expiresAt;
    }
}
