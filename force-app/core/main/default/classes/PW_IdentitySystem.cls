/**
 * Record access for portal sign-in: Portal Sessions, Login Challenges, and the Contact or User
 * behind them.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), yet sign-in must find the Contact
 * for an email address and read and write sessions and challenges before anyone is signed in.
 * Only `PW_IdentityResolver`, `PW_MagicLinkService`, and `PW_IdentityCleanupJob` call this class.
 * Every query filters by a digest, an Id, or an email address supplied by those classes, and
 * nothing here returns records to a client.
 */
public without sharing class PW_IdentitySystem {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads sessions that can still sign someone in: not revoked, not expired, with a Contact.
     * @param digests session digests
     * @return the matching sessions
     */
    public static List<PW_Portal_Session__c> activeSessionsByDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT Id, PW_Contact__c, PW_Session_Digest__c, PW_Mode__c, PW_Expires_At__c, PW_Last_Used_At__c
            FROM PW_Portal_Session__c
            WHERE
                PW_Session_Digest__c IN :digests
                AND PW_Revoked__c = FALSE
                AND PW_Expires_At__c > :now
                AND PW_Contact__c != NULL
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Saves new sessions.
     * @param sessions unsaved sessions
     */
    public static void insertSessions(List<PW_Portal_Session__c> sessions) {
        Database.insert(sessions, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves changes to sessions, such as the last-used time.
     * @param sessions saved sessions with changed fields
     */
    public static void updateSessions(List<PW_Portal_Session__c> sessions) {
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves last-used times. Rows that cannot be saved (for example, locked by a parallel request)
     * are skipped, because a missed last-used time must never fail a request.
     * @param sessions sessions with only Id and PW_Last_Used_At__c set
     * @return the number of sessions saved
     */
    public static Integer touchSessions(List<PW_Portal_Session__c> sessions) {
        Integer saved = 0;
        for (Database.SaveResult result : Database.update(sessions, false, AccessLevel.SYSTEM_MODE)) {
            if (result.isSuccess()) {
                saved++;
            }
        }
        return saved;
    }

    /**
     * Revokes the sessions with these digests.
     * @param digests session digests
     * @return the number of sessions revoked
     */
    public static Integer revokeByDigest(Set<String> digests) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id, PW_Revoked__c
            FROM PW_Portal_Session__c
            WHERE PW_Session_Digest__c IN :digests AND PW_Revoked__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        for (PW_Portal_Session__c session : sessions) {
            session.PW_Revoked__c = true;
        }
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
        return sessions.size();
    }

    /**
     * Returns the Contact behind a user, or null for internal and guest users.
     * @param userId the user
     * @return the Contact Id or null
     */
    public static Id contactIdForUser(Id userId) {
        List<User> users = [SELECT ContactId FROM User WHERE Id = :userId WITH SYSTEM_MODE LIMIT 1];
        return users.isEmpty() ? null : users[0].ContactId;
    }

    /**
     * Finds the Contact for each email address. When several Contacts share an address, the most
     * recently changed one wins.
     * @param normalizedEmails lowercase, trimmed addresses
     * @return Contact Id by normalized address; addresses with no Contact are absent
     */
    public static Map<String, Id> contactIdsByEmail(Set<String> normalizedEmails) {
        Map<String, Id> byEmail = new Map<String, Id>();
        for (Contact person : [
            SELECT Id, Email
            FROM Contact
            WHERE Email IN :normalizedEmails
            WITH SYSTEM_MODE
            ORDER BY LastModifiedDate DESC, Id DESC
            LIMIT :MAX_ROWS
        ]) {
            String key = PW_Digest.normalizeEmail(person.Email);
            if (!byEmail.containsKey(key)) {
                byEmail.put(key, person.Id);
            }
        }
        return byEmail;
    }

    /**
     * Saves new login challenges.
     * @param challenges unsaved challenges
     */
    public static void insertChallenges(List<PW_Login_Challenge__c> challenges) {
        Database.insert(challenges, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves changes to login challenges.
     * @param challenges saved challenges with changed fields
     */
    public static void updateChallenges(List<PW_Login_Challenge__c> challenges) {
        Database.update(challenges, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads and locks open challenges (not consumed, not expired) by link digest.
     * @param digests link digests
     * @return the matching challenges
     */
    public static List<PW_Login_Challenge__c> openChallengesByLinkDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT Id, PW_Contact__c, PW_Email_Digest__c, PW_Code_Digest__c, PW_Link_Digest__c, PW_Attempts__c
            FROM PW_Login_Challenge__c
            WHERE PW_Link_Digest__c IN :digests AND PW_Consumed__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * Reads and locks open challenges (not consumed, not expired) by email digest.
     * @param digests email digests
     * @return the matching challenges
     */
    public static List<PW_Login_Challenge__c> openChallengesByEmailDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT Id, PW_Contact__c, PW_Email_Digest__c, PW_Code_Digest__c, PW_Link_Digest__c, PW_Attempts__c
            FROM PW_Login_Challenge__c
            WHERE PW_Email_Digest__c IN :digests AND PW_Consumed__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }
}
