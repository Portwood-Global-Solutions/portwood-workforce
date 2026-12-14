/**
 * Resolves who a portal request acts as. Every portal entry point calls `resolve(token)` first
 * and gets the volunteer's Contact, or a kiosk's device, back, or a NotAuthorizedException.
 * Callers never check which identity mode is on.
 *
 * - Small org mode: the token is a Portal Session value from a magic link. It is digested with
 *   SHA-256, matched against an active session (not revoked, not expired) in constant time, and
 *   the session's last-used time is updated. The session must still point at the Contact it was
 *   made for, and that Contact must still have the email address it was made for; otherwise it
 *   fails closed (red team RT-02: a merge moves sessions to the surviving Contact, and an email
 *   change means the address that proved who the volunteer is now belongs to someone else).
 * - Large org mode: no token; the logged-in Experience Cloud user's Contact is used.
 * - Both: a token, when sent, must be valid; with no token the logged-in user's Contact is used.
 * - Kiosk sessions, in every mode (a kiosk tablet never logs in): a session with Sign-In Type
 *   Kiosk resolves to the kiosk's device, with no Contact, through `PW_KioskIdentity`, which
 *   checks that Kiosk On is checked and that the session still belongs to an Active device. Only
 *   a kiosk session may name a device.
 *
 * Anything else fails closed, with the same answer whatever the reason. Record access goes
 * through `PW_IdentitySystem`.
 */
public inherited sharing class PW_IdentityResolver {
    /** Magic link only. */
    public static final String MODE_SMALL = 'Small';
    /** Experience Cloud logins only. */
    public static final String MODE_LARGE = 'Large';
    /** Either way of signing in. */
    public static final String MODE_BOTH = 'Both';

    private static final Integer TOUCH_INTERVAL_MINUTES = 5;
    private static final String SETTINGS_RECORD = 'Default';

    @TestVisible
    private static String modeOverride;
    @TestVisible
    private static Id portalContactOverride;

    /**
     * Resolves the identity for a request, failing closed.
     * @param token the Portal Session value the client sent, or blank
     * @return the identity
     * @throws PW_Exception.NotAuthorizedException when there is no valid identity
     */
    public static PW_Identity resolve(String token) {
        String mode = identityMode();
        if (String.isNotBlank(token)) {
            return resolveSession(token, mode != MODE_LARGE);
        }
        if (mode == MODE_SMALL) {
            throw PW_Exception.notAuthorized('No portal session was sent');
        }
        return resolvePortalUser();
    }

    /**
     * The identity mode from Portwood Settings: Small, Large, or Both. Small when unset.
     * @return the mode
     */
    public static String identityMode() {
        if (String.isNotBlank(modeOverride)) {
            return modeOverride;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        String mode = settings == null ? null : settings.PW_Identity_Mode__c;
        if (mode == MODE_LARGE || mode == MODE_BOTH) {
            return mode;
        }
        return MODE_SMALL;
    }

    private static PW_Identity resolveSession(String value, Boolean peopleMaySignIn) {
        if (!PW_Digest.isUrlValue(value)) {
            throw PW_Exception.notAuthorized('The portal session value is malformed');
        }
        PW_Portal_Session__c match = activeSession(PW_Digest.sha256Hex(value));
        if (match == null) {
            throw PW_Exception.notAuthorized('No active portal session matches');
        }
        String mode = String.isBlank(match.PW_Mode__c) ? PW_Identity.MODE_MAGIC_LINK : match.PW_Mode__c;
        PW_Identity identity = mode == PW_Identity.MODE_KIOSK
            ? PW_KioskIdentity.forSession(match)
            : personIdentity(match, mode, peopleMaySignIn);
        touch(match);
        return identity;
    }

    private static PW_Identity personIdentity(PW_Portal_Session__c session, String mode, Boolean peopleMaySignIn) {
        if (!peopleMaySignIn) {
            throw PW_Exception.notAuthorized('Portal sessions are off in large org mode');
        }
        if (session.PW_Kiosk_Device__c != null) {
            throw PW_Exception.notAuthorized('Only a kiosk session may name a kiosk device');
        }
        if (!isBound(session)) {
            throw PW_Exception.notAuthorized('The portal session no longer matches its person or email address');
        }
        return new PW_Identity(session.PW_Contact__c, mode, session.Id);
    }

    /**
     * Finds the active session with a digest, comparing in constant time.
     * @param digest the digest of the session value sent
     * @return the session, or null
     */
    private static PW_Portal_Session__c activeSession(String digest) {
        PW_Portal_Session__c match;
        for (PW_Portal_Session__c session : PW_IdentitySystem.activeSessionsByDigest(new Set<String>{ digest })) {
            if (PW_Digest.constantTimeEquals(session.PW_Session_Digest__c, digest)) {
                match = session;
            }
        }
        return match;
    }

    /**
     * Says whether a session still belongs to the Contact and email address it was made for.
     * @param session an active session read with its binding fields and PW_Contact__r.Email
     * @return true when the Contact and its current address both match
     */
    private static Boolean isBound(PW_Portal_Session__c session) {
        if (session.PW_Contact__c == null || session.PW_Contact__r == null) {
            return false;
        }
        Boolean sameContact = String.valueOf(session.PW_Contact__c).equals(session.PW_Issued_Contact_Id__c);
        String currentEmail = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(session.PW_Contact__r.Email));
        return sameContact && PW_Digest.constantTimeEquals(currentEmail, session.PW_Email_Digest__c);
    }

    private static PW_Identity resolvePortalUser() {
        if (UserInfo.getUserType() == 'Guest') {
            throw PW_Exception.notAuthorized('The guest user has no Contact');
        }
        Id contactId = portalContactOverride != null
            ? portalContactOverride
            : PW_IdentitySystem.contactIdForUser(UserInfo.getUserId());
        if (contactId == null) {
            throw PW_Exception.notAuthorized('The logged-in user has no Contact');
        }
        return new PW_Identity(contactId, PW_Identity.MODE_PORTAL_USER, null);
    }

    /**
     * Records when a session was last used, at most every few minutes. Skipped where DML is not
     * allowed (cacheable Apex), and never fails the request.
     * @param session the session that signed the request in
     */
    private static void touch(PW_Portal_Session__c session) {
        Datetime now = Datetime.now();
        Boolean stale =
            session.PW_Last_Used_At__c == null ||
            session.PW_Last_Used_At__c.addMinutes(TOUCH_INTERVAL_MINUTES) <= now;
        Boolean canWrite = Limits.getDmlStatements() < Limits.getLimitDmlStatements();
        if (stale && canWrite) {
            PW_IdentitySystem.touchSessions(
                new List<PW_Portal_Session__c>{ new PW_Portal_Session__c(Id = session.Id, PW_Last_Used_At__c = now) }
            );
        }
    }
}
