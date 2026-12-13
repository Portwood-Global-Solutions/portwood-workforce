/**
 * RED TEAM HARNESS ONLY. Never packaged; deploy it only to a throwaway scratch org (see
 * docs/security/m0-red-team.md).
 *
 * Seeds sign-in records with values the API scripts know, standing in for reading the email. The
 * scripts call it from anonymous Apex as the org admin. Since RT-04 no permission set may create
 * or edit sessions or challenges or read their digests, so anonymous Apex (which compiles against
 * the admin's field access) can no longer write them; this class writes them in system mode, the
 * way PW_MagicLinkService does, through PW_IdentitySystem.
 *
 * Why "without sharing": the records it writes are reachable only in system mode by design.
 */
public without sharing class PW_RedTeamSeed {
    /**
     * Saves an open challenge for a Contact with a known code and a new link value, exactly as
     * PW_LoginChallengeDomain.issue stores one.
     * @param contactId the volunteer
     * @param email the address the challenge is for
     * @param code the 6-digit code
     * @return the raw link value
     */
    public static String challenge(Id contactId, String email, String code) {
        String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(email));
        PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(contactId, emailDigest);
        issued.challenge.PW_Otp_Digest__c = PW_LoginChallengeDomain.codeDigest(emailDigest, code);
        PW_IdentitySystem.saveChallenges(new List<PW_Login_Challenge__c>{ issued.challenge });
        return issued.linkValue;
    }

    /**
     * Saves an active magic-link session for a Contact.
     * @param contactId the volunteer
     * @param lastUsedDaysAgo days since the session was last used
     * @return the raw session value a client would send
     */
    public static String session(Id contactId, Integer lastUsedDaysAgo) {
        String value = PW_Digest.randomUrlValue();
        PW_IdentitySystem.insertSessions(
            new List<PW_Portal_Session__c>{
                new PW_Portal_Session__c(
                    PW_Contact__c = contactId,
                    PW_Session_Digest__c = PW_Digest.sha256Hex(value),
                    PW_Mode__c = PW_Identity.MODE_MAGIC_LINK,
                    PW_Expires_At__c = Datetime.now().addDays(PW_MagicLinkService.SESSION_DAYS),
                    PW_Last_Used_At__c = Datetime.now().addDays(-lastUsedDaysAgo),
                    PW_Revoked__c = false
                )
            }
        );
        return value;
    }

    /**
     * Moves every session of a Contact past its expiry.
     * @param contactId the volunteer
     */
    public static void expireSessions(Id contactId) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id
            FROM PW_Portal_Session__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            LIMIT 200
        ];
        for (PW_Portal_Session__c session : sessions) {
            session.PW_Expires_At__c = Datetime.now().addMinutes(-1);
        }
        PW_IdentitySystem.updateSessions(sessions);
    }
}
