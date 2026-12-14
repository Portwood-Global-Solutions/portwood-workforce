/**
 * Record reads for the portal's sign-in operations that run before or right after a volunteer
 * signs in: who a new session belongs to, who the signed-in volunteer is, their devices, and the
 * state of the newest sign-in challenge for an address.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), so it cannot read Contacts, Portal
 * Sessions, or Login Challenges. Each query here is filtered to one Contact Id that
 * `PW_IdentityResolver` resolved, one session digest the org just issued, or one email digest, so
 * a caller only ever reads its own records. Only `PW_PortalIdentitySignInService` calls this
 * class, and it returns DTOs with allow-listed fields, never these records. Writes to sessions and
 * challenges stay in `PW_IdentitySystem`.
 *
 * Welcome links (`activeWithEmail`, A39): issueWelcomeLinks is system-only, and Intake's
 * auto-approval calls it as the Automated Process user, who holds no Portwood permission set and so
 * cannot read the Contacts it was just asked to welcome. The read takes only the Contacts the
 * system caller named (at most 200), keeps only Active people with an email, and the service turns
 * each into a link for that person alone.
 */
public without sharing class PW_PortalIdentitySignInSystem {
    private static final Integer MAX_SESSIONS = 200;
    private static final Integer MAX_PEOPLE = 200;

    /**
     * Active volunteers with an email address, from these Contacts, whoever runs the call.
     * @param contactIds the Contacts a system caller named
     * @return the Contacts with Email, that are Active and have an email address
     */
    public static List<Contact> activeWithEmail(Set<Id> contactIds) {
        Set<Id> ids = contactIds == null ? new Set<Id>() : contactIds;
        String active = PW_PortalIdentitySignInSelector.STATUS_ACTIVE;
        return [
            SELECT Id, Email
            FROM Contact
            WHERE Id IN :ids AND Email != NULL AND PW_Volunteer_Status__c = :active
            WITH SYSTEM_MODE
            LIMIT :MAX_PEOPLE
        ];
    }

    /**
     * The Contact a new session belongs to, with what the portal shows after sign-in.
     * @param sessionDigest the SHA-256 digest of the session key just issued
     * @return the Contact with FirstName, Lead Volunteer, and up to one group it leads; null when
     *     no session has the digest
     */
    public static Contact sessionOwner(String sessionDigest) {
        List<Contact> owners = [
            SELECT Id, FirstName, PW_Is_Lead__c, (SELECT Id FROM PW_Led_Groups__r LIMIT 1)
            FROM Contact
            WHERE Id IN (SELECT PW_Contact__c FROM PW_Portal_Session__c WHERE PW_Session_Digest__c = :sessionDigest)
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return owners.isEmpty() ? null : owners[0];
    }

    /**
     * The signed-in volunteer, with the fields the portal's header and menus need.
     * @param contactId the Contact `PW_IdentityResolver` resolved
     * @return the Contact, or null when it is gone
     */
    public static Contact portalContact(Id contactId) {
        List<Contact> people = [
            SELECT
                Id,
                FirstName,
                LastName,
                Email,
                PW_Is_Lead__c,
                PW_Manages_Household__c,
                PW_Is_Minor__c,
                PW_Preferred_Language__c,
                (SELECT Id FROM PW_Led_Groups__r LIMIT 1)
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return people.isEmpty() ? null : people[0];
    }

    /**
     * The volunteer's live sessions (not revoked, not expired), most recently used first. The
     * session digest is left out on purpose.
     * @param contactId the Contact `PW_IdentityResolver` resolved
     * @return the sessions
     */
    public static List<PW_Portal_Session__c> liveSessions(Id contactId) {
        Datetime now = Datetime.now();
        return [
            SELECT Id, PW_Device_Label__c, PW_Last_Used_At__c, PW_Expires_At__c
            FROM PW_Portal_Session__c
            WHERE PW_Contact__c = :contactId AND PW_Revoked__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
            ORDER BY PW_Last_Used_At__c DESC NULLS LAST, CreatedDate DESC, Id DESC
            LIMIT :MAX_SESSIONS
        ];
    }

    /**
     * Who a session belongs to, so a volunteer can sign out only their own devices.
     * @param sessionId the session the client named
     * @return the session with its Contact, or null when there is no such session
     */
    public static PW_Portal_Session__c sessionById(Id sessionId) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id, PW_Contact__c
            FROM PW_Portal_Session__c
            WHERE Id = :sessionId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return sessions.isEmpty() ? null : sessions[0];
    }

    /**
     * Says whether the newest sign-in challenge for an address can no longer be used: it was
     * used, retired, locked by wrong codes, or has expired. Known and unknown addresses get the
     * same answer for the same history, because an unknown address's request also makes a
     * challenge.
     * @param emailDigest the digest of the normalized address
     * @return true when the newest challenge is closed; false when it is open or there is none
     */
    public static Boolean newestChallengeIsClosed(String emailDigest) {
        List<PW_Login_Challenge__c> newest = [
            SELECT PW_Consumed__c, PW_Attempts__c, PW_Expires_At__c
            FROM PW_Login_Challenge__c
            WHERE PW_Email_Digest__c = :emailDigest
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Name DESC
            LIMIT 1
        ];
        if (newest.isEmpty()) {
            return false;
        }
        PW_Login_Challenge__c challenge = newest[0];
        return challenge.PW_Consumed__c ||
            PW_LoginChallengeDomain.isLocked(challenge) ||
            challenge.PW_Expires_At__c <= Datetime.now();
    }
}
