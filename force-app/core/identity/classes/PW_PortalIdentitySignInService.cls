/**
 * The SignIn part of the PortalIdentity service (score/contracts/portal-identity.yaml): sign-in,
 * sign-out, who am I, and sessions, in small org mode with magic links.
 *
 * It is a thin layer over the hardened sign-in core from the red team rounds, which it never
 * bypasses: `PW_MagicLinkService` makes and trades challenges, `PW_SignInLimits` and
 * `PW_SharedLimit` count every request, and `PW_IdentityResolver` resolves every session before
 * an operation that needs one runs (in the generated `PW_GuestPortalIdentityResource`). This class
 * adds what the contract asks on top: input checks, the labeled errors, a per-network limit on link
 * trades, and the DTOs the portal reads.
 *
 * The sign-in email is sent by the core's `PW_MagicLinkEmailJob`, not by Messaging.sendTemplated,
 * so a request for an unknown address keeps doing the same database work as a known one and the
 * email keeps its red team protections; the job writes the code as `readableCode` shows it.
 *
 * The code a volunteer types is never checked for form here. Whatever its length or characters,
 * it goes to `PW_MagicLinkService.exchangeCode` and is answered like any wrong code.
 *
 * A failed trade is thrown as a labeled error. The generated REST resource answers it without
 * rolling back, so the wrong-code count the core saved stays saved.
 */
public with sharing class PW_PortalIdentitySignInService implements PW_IPortalIdentitySignInService {
    /** Message key for the answer to a sign-in request: check your email. */
    public static final String MESSAGE_CHECK_EMAIL = 'signIn.check.body';
    /** Message key for the answer to a sign-out: back to the sign-in page. */
    public static final String MESSAGE_SIGNED_OUT = 'signIn.title';
    /** Label key: the link or code can no longer be used. */
    public static final String LABEL_LINK_EXPIRED = 'PW_Error_Idn_Link_Expired';
    /** Label key: the code does not match. */
    public static final String LABEL_CODE_WRONG = 'PW_Error_Idn_Code_Wrong';
    /** Label key: too many items in one call. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Link trades allowed per network per window. */
    public static final Integer LINK_TRADES_PER_WINDOW = PW_MagicLinkService.IP_REQUESTS_PER_WINDOW;
    /** Days a welcome link works when Portwood Settings has none. */
    public static final Integer DEFAULT_WELCOME_LINK_DAYS = 7;

    private static final String SETTINGS_RECORD = 'Default';
    private static final Inputs INPUTS = new Inputs();

    /**
     * Emails a one-time link and code. The answer is the same for every valid address.
     * @param request the address; returnPath is never carried into the email
     * @return the same answer for every email, known or not
     */
    public PW_SignInAckDto requestSignIn(PW_SignInRequestDto request) {
        String email = request?.email;
        INPUTS.email(email);
        PW_MagicLinkService.RequestResult sent = PW_MagicLinkService.requestLink(email, null);
        PW_SignInAckDto ack = new PW_SignInAckDto();
        ack.messageKey = MESSAGE_CHECK_EMAIL;
        ack.codeLength = sent.codeDigits;
        return ack;
    }

    /**
     * Trades the emailed link for a session on this device.
     * @param linkKey the key after "#" in the link
     * @param deviceLabel a short name for the device
     * @return the new session; its key is shown once
     */
    public PW_PortalSessionInfoDto exchangeLink(String linkKey, String deviceLabel) {
        INPUTS.linkKey(linkKey);
        INPUTS.deviceLabel(deviceLabel);
        PW_RateLimiter.check(
            'link:ip:' + PW_SourceNetwork.subject(null),
            LINK_TRADES_PER_WINDOW,
            PW_MagicLinkService.WINDOW_SECONDS
        );
        PW_MagicLinkService.SessionResult result = PW_MagicLinkService.exchangeLink(linkKey, deviceLabel);
        if (!result.success) {
            throw refused(LABEL_LINK_EXPIRED);
        }
        return sessionInfo(result);
    }

    /**
     * Trades the email and 6-digit code for a session. A wrong code is counted against the
     * address's newest challenge; once that challenge is used up, the answer says to ask again.
     * @param exchange the address and code
     * @param deviceLabel a short name for the device
     * @return the new session; its key is shown once
     */
    public PW_PortalSessionInfoDto exchangeCode(PW_CodeExchangeDto exchange, String deviceLabel) {
        String email = exchange?.email;
        INPUTS.email(email);
        INPUTS.deviceLabel(deviceLabel);
        // The code itself is never checked here: a code of the wrong form goes to the core as is,
        // which counts it and answers it exactly like a wrong code (IDN-009).
        PW_MagicLinkService.SessionResult result = PW_MagicLinkService.exchangeCode(email, exchange.code, deviceLabel);
        if (!result.success) {
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(email));
            throw refused(
                PW_PortalIdentitySignInSystem.newestChallengeIsClosed(emailDigest)
                    ? LABEL_LINK_EXPIRED
                    : LABEL_CODE_WRONG
            );
        }
        return sessionInfo(result);
    }

    /**
     * Ends this device's session. A logged-in portal user has no session to end.
     * @param identity the resolved portal identity
     * @return accepted, for every caller
     */
    public PW_SubmitResultDto signOut(PW_Identity identity) {
        if (identity.sessionId != null) {
            PW_IdentitySystem.revokeSessionsById(new Set<Id>{ identity.sessionId });
        }
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = MESSAGE_SIGNED_OUT;
        return result;
    }

    /**
     * Who the session belongs to, for the portal's header and menus.
     * @param identity the resolved portal identity
     * @return the signed-in volunteer, with no Id, birthdate, or digest
     */
    public PW_WhoAmIDto whoAmI(PW_Identity identity) {
        Contact person = PW_PortalIdentitySignInSystem.portalContact(identity.contactId);
        if (person == null) {
            throw PW_Exception.notAuthorized('The signed-in Contact is gone');
        }
        PW_WhoAmIDto who = new PW_WhoAmIDto();
        who.firstName = person.FirstName;
        who.lastName = person.LastName;
        who.email = person.Email;
        who.lead = person.PW_Is_Lead__c;
        who.groupLeader = !person.PW_Led_Groups__r.isEmpty();
        who.householdManager = person.PW_Manages_Household__c;
        who.preferredLanguage = person.PW_Preferred_Language__c;
        who.minor = person.PW_Is_Minor__c;
        return who;
    }

    /**
     * The signed-in volunteer's live devices, most recently used first.
     * @param identity the resolved portal identity
     * @return one entry per device
     */
    public List<PW_DeviceSessionViewDto> listMySessions(PW_Identity identity) {
        List<PW_DeviceSessionViewDto> devices = new List<PW_DeviceSessionViewDto>();
        for (PW_Portal_Session__c session : PW_PortalIdentitySignInSystem.liveSessions(identity.contactId)) {
            PW_DeviceSessionViewDto device = new PW_DeviceSessionViewDto();
            device.sessionId = session.Id;
            device.deviceLabel = session.PW_Device_Label__c;
            device.lastUsedAt = session.PW_Last_Used_At__c;
            device.expiresAt = session.PW_Expires_At__c;
            device.current = session.Id == identity.sessionId;
            devices.add(device);
        }
        return devices;
    }

    /**
     * Signs out one of the signed-in volunteer's own devices.
     * @param identity the resolved portal identity
     * @param sessionId the device's session
     * @return the devices still signed in
     */
    public List<PW_DeviceSessionViewDto> revokeMySession(PW_Identity identity, Id sessionId) {
        INPUTS.sessionId(sessionId);
        PW_Portal_Session__c session = PW_PortalIdentitySignInSystem.sessionById(sessionId);
        if (session == null) {
            throw refused(PW_RestSupport.LABEL_NOT_FOUND);
        }
        if (session.PW_Contact__c != identity.contactId) {
            throw PW_Exception.notAuthorized('The session belongs to someone else');
        }
        PW_IdentitySystem.revokeSessionsById(new Set<Id>{ sessionId });
        return listMySessions(identity);
    }

    /**
     * Staff sign volunteers out of every device. Sessions are read in user mode, so a user who
     * may not see them revokes none.
     * @param contactIds at most 200 Contacts
     * @return the number of sessions revoked
     */
    public Integer revokeSessions(List<Id> contactIds) {
        Set<Id> people = new Set<Id>(INPUTS.atMostMaxItems(contactIds));
        try {
            return PW_MagicLinkService.revokeForContacts(people);
        } catch (QueryException error) {
            // The user-mode read refused: the user may not see Portal Sessions.
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    /**
     * Makes one welcome link per Active volunteer with an email address. The link key is in the
     * answer once; the org stores only its digest.
     * @param contactIds at most 200 Contacts
     * @return one link per person who gets one
     */
    public List<PW_WelcomeLinkDto> issueWelcomeLinks(List<Id> contactIds) {
        Set<Id> asked = new Set<Id>(INPUTS.atMostMaxItems(contactIds));
        List<PW_WelcomeLinkDto> links = new List<PW_WelcomeLinkDto>();
        if (asked.isEmpty()) {
            return links;
        }
        Datetime expiresAt = Datetime.now().addDays(welcomeLinkDays());
        // Read the portal's address once for every link; reading it costs queries.
        String portal = PW_MagicLinkService.portalBaseUrl();
        List<PW_Login_Challenge__c> challenges = new List<PW_Login_Challenge__c>();
        for (Contact person : new PW_PortalIdentitySignInSelector().selectActiveWithEmail(asked)) {
            PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(
                person.Id,
                PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email))
            );
            issued.challenge.PW_Expires_At__c = expiresAt;
            challenges.add(issued.challenge);
            PW_WelcomeLinkDto link = new PW_WelcomeLinkDto();
            link.contactId = person.Id;
            link.loginLink = loginLink(portal, issued.linkValue);
            link.expiresAt = expiresAt;
            links.add(link);
        }
        PW_IdentitySystem.saveChallenges(challenges);
        return links;
    }

    private static PW_PortalSessionInfoDto sessionInfo(PW_MagicLinkService.SessionResult result) {
        Contact owner = PW_PortalIdentitySignInSystem.sessionOwner(PW_Digest.sha256Hex(result.sessionValue));
        PW_PortalSessionInfoDto info = new PW_PortalSessionInfoDto();
        info.sessionKey = result.sessionValue;
        info.expiresAt = result.expiresAt;
        info.firstName = owner?.FirstName;
        info.lead = owner?.PW_Is_Lead__c == true;
        info.groupLeader = owner?.PW_Led_Groups__r?.isEmpty() == false;
        return info;
    }

    // The same URL PW_MagicLinkService.signInUrl builds, from an address read once.
    private static String loginLink(String portal, String linkValue) {
        if (String.isBlank(portal)) {
            return null;
        }
        return portal.removeEnd('/') +
            PW_MagicLinkService.SIGN_IN_PATH +
            '#' +
            PW_MagicLinkService.LINK_FRAGMENT +
            '=' +
            linkValue;
    }

    private static Integer welcomeLinkDays() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Decimal days = settings?.PW_Welcome_Link_Days__c;
        return days == null || days < 1 ? DEFAULT_WELCOME_LINK_DAYS : days.intValue();
    }

    private static PW_Exception refused(String labelKey) {
        return new PW_Exception('Sign-in refused: ' + labelKey).withLabelKey(labelKey);
    }

    // Checks the type, length, and format of every input before any record is read. Each check
    // throws PW_Error_Validation for a bad value.
    private class Inputs {
        private final Integer maxItems = 200;
        private final String emailFormat = '[^@\\s]+@[^@\\s]+\\.[^@\\s]+';

        /**
         * Checks an email address: at most 80 characters, with one "@" and a dot after it.
         * @param email the address
         */
        public void email(String email) {
            refuseUnless(email?.length() <= 80 && Pattern.matches(emailFormat, email.trim()));
        }

        /**
         * Checks a link key: 1 to 64 letters, digits, "-", or "_".
         * @param linkKey the key
         */
        public void linkKey(String linkKey) {
            refuseUnless(linkKey != null && Pattern.matches('[A-Za-z0-9_-]{1,64}', linkKey));
        }

        /**
         * Checks a device label: not blank, at most 80 characters.
         * @param deviceLabel the label
         */
        public void deviceLabel(String deviceLabel) {
            refuseUnless(String.isNotBlank(deviceLabel) && deviceLabel.length() <= 80);
        }

        /**
         * Checks a Portal Session Id.
         * @param sessionId the Id
         */
        public void sessionId(Id sessionId) {
            refuseUnless(sessionId?.getSobjectType() == PW_Portal_Session__c.SObjectType);
        }

        /**
         * Checks a list of Ids: at most 200.
         * @param ids the Ids, or null
         * @return the Ids, or an empty list for null
         */
        public List<Id> atMostMaxItems(List<Id> ids) {
            if (ids?.size() > maxItems) {
                throw refused(LABEL_TOO_MANY);
            }
            return ids == null ? new List<Id>() : ids;
        }

        private void refuseUnless(Boolean valid) {
            if (!valid) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Sign-in input failed validation');
            }
        }
    }
}
