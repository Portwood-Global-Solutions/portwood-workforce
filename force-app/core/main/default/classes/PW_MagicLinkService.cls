/**
 * Magic-link sign-in for small org mode.
 *
 * 1. `requestLink(email, ip)`: makes a one-time link value and a 6-digit code, stores only their
 *    digests in a `PW_Login_Challenge__c` that expires in 15 minutes, retires any older open
 *    challenge for the address, and queues the email. Known and unknown addresses take the same
 *    steps (an unknown address gets a challenge with no Contact, which can never sign in, and no
 *    email), so the response and its timing are the same.
 * 2. `exchangeLink(linkValue, device)` or `exchangeCode(email, code, device)`: turns an open
 *    challenge into a 30-day `PW_Portal_Session__c` and returns the session value once. Only its
 *    digest is stored. A code is checked only against the address's newest challenge; a wrong code
 *    counts against it and five wrong codes lock it. The session is bound to the Contact and its
 *    email address, so it stops working if either changes.
 * 3. `signOut(sessionValue)`, `revokeSessions(ids)`, `revokeForContacts(ids)`: end sessions.
 *
 * Rate limits (red team RT-01, RT-07, RT-10): sign-in requests per address (5 per 15 minutes, 10
 * a day) and per network (30 per 15 minutes); code checks per address (10 per 15 minutes, 30 a
 * day) and per network (30 per 15 minutes). The network is the caller's IP address as the
 * platform reports it (`RestContext.request.remoteAddress`), an IPv6 address counted per /64,
 * and a request with no address shares one count with every other such request.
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
    public static final Integer CODE_DIGITS = 6;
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
    /** Label of the Experience Builder site that serves the portal. */
    public static final String PORTAL_SITE_LABEL = 'PW_Volunteer_Portal';
    /** Portal path that reads the link value from the URL fragment and calls exchangeLink. */
    public static final String SIGN_IN_PATH = '/sign-in';
    /** URL fragment name for the link value. A fragment is never sent to a server or a referrer. */
    public static final String LINK_FRAGMENT = 'link';

    private static final Integer MAX_EMAIL_LENGTH = 254;
    private static final Integer MAX_DEVICE_LABEL_LENGTH = 80;
    private static final String EMAIL_FORMAT = '[^@\\s]+@[^@\\s]+\\.[^@\\s]+';
    private static final String SETTINGS_RECORD = 'Default';
    private static final String HTTPS_URL_FORMAT = 'https://[^\\s#?]+';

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
        enforceLimits(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule('request:email:' + emailDigest, EMAIL_REQUESTS_PER_WINDOW, WINDOW_SECONDS),
                new PW_RateLimiter.Rule('request:email:day:' + emailDigest, EMAIL_REQUESTS_PER_DAY, DAY_SECONDS),
                new PW_RateLimiter.Rule(
                    'request:ip:' + PW_SourceNetwork.subject(sourceIp),
                    IP_REQUESTS_PER_WINDOW,
                    WINDOW_SECONDS
                )
            }
        );

        Id contactId = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ normalized }).get(normalized);
        PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(contactId, emailDigest);
        List<PW_Login_Challenge__c> changed = PW_LoginChallengeDomain.retire(
            PW_IdentitySystem.openChallengesByEmailDigest(new Set<String>{ emailDigest })
        );
        changed.add(issued.challenge);
        PW_IdentitySystem.saveChallenges(changed);
        List<PW_MagicLinkEmailJob.Delivery> deliveries = new List<PW_MagicLinkEmailJob.Delivery>();
        if (contactId != null) {
            deliveries.add(new PW_MagicLinkEmailJob.Delivery(contactId, emailDigest, issued));
        }
        System.enqueueJob(new PW_MagicLinkEmailJob(deliveries));
        return new RequestResult();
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
     * Signs in with the email address and the 6-digit code from the email. The code is checked
     * only against the address's newest open challenge, and a wrong code counts against that
     * challenge; the result must be returned, not thrown, so that count is saved. Checks are
     * limited per address and per network, the network read from the request by
     * `PW_SourceNetwork` (never from a value the client sends).
     * @param email the address the code was sent to
     * @param code the 6-digit code
     * @param deviceLabel a short description of the device
     * @return a successful SessionResult with the session value, or an unsuccessful one
     * @throws PW_Exception.RateLimitedException when the address or network checked too many codes
     */
    public static SessionResult exchangeCode(String email, String code, String deviceLabel) {
        String normalized = PW_Digest.normalizeEmail(email);
        if (!isEmail(normalized) || code == null || !Pattern.matches('[0-9]{' + CODE_DIGITS + '}', code)) {
            return new SessionResult();
        }
        String emailDigest = PW_Digest.sha256Hex(normalized);
        enforceLimits(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule('verify:email:' + emailDigest, CODE_CHECKS_PER_WINDOW, WINDOW_SECONDS),
                new PW_RateLimiter.Rule('verify:email:day:' + emailDigest, CODE_CHECKS_PER_DAY, DAY_SECONDS),
                new PW_RateLimiter.Rule(
                    'verify:ip:' + PW_SourceNetwork.subject(null),
                    CODE_CHECKS_PER_IP_PER_WINDOW,
                    WINDOW_SECONDS
                )
            }
        );

        List<PW_Login_Challenge__c> open = PW_IdentitySystem.openChallengesByEmailDigest(
            new Set<String>{ emailDigest }
        );
        PW_Login_Challenge__c newest = PW_LoginChallengeDomain.newest(open);
        List<PW_Login_Challenge__c> answered = newest == null
            ? new List<PW_Login_Challenge__c>()
            : new List<PW_Login_Challenge__c>{ newest };
        PW_Login_Challenge__c match = PW_LoginChallengeDomain.matchCode(
            answered,
            PW_LoginChallengeDomain.codeDigest(emailDigest, code)
        );
        if (match == null) {
            PW_IdentitySystem.updateChallenges(PW_LoginChallengeDomain.countWrongCode(answered));
        }
        return consume(match, deviceLabel);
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
     * The portal's address: Portal Address in Portwood Settings when it is an https URL, otherwise
     * the secure address of the portal's Experience Builder site. Never the org's internal domain
     * or the site's Visualforce path, which do not serve the portal (red team RT-08), and never
     * anything from the request, which a caller could set.
     * @return the https address, or null when there is none
     */
    public static String portalBaseUrl() {
        if (portalUrlOverride != null) {
            return portalUrlOverride;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        if (settings != null && settings.PW_Portal_Url__c != null) {
            String configured = settings.PW_Portal_Url__c.trim();
            if (Pattern.matches(HTTPS_URL_FORMAT, configured)) {
                return configured;
            }
        }
        return PW_IdentitySystem.portalSiteUrl(PORTAL_SITE_LABEL);
    }

    private static void enforceLimits(List<PW_RateLimiter.Rule> rules) {
        if (PW_RateLimiter.tryAcquire(rules).values().contains(false)) {
            throw PW_Exception.rateLimited('Sign-in rate limit reached');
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
