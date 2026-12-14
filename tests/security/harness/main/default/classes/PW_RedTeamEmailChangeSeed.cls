/**
 * RED TEAM HARNESS ONLY. Never packaged; deploy it only to a throwaway scratch org (see
 * docs/security/m0-red-team.md).
 *
 * Gives the email change scripts (tests/security/api/email-change.security.test.ts) keys they
 * know, standing in for reading the approve and verify emails. The scripts call it from anonymous
 * Apex as the org admin. No permission set may write Login Challenges or read their digests
 * (RT-04), so this class writes them in system mode, as PW_PortalIdentityEmailChangeSystem does.
 *
 * Why "without sharing": the records it writes are reachable only in system mode by design.
 */
public without sharing class PW_RedTeamEmailChangeSeed {
    /**
     * Saves an open email change waiting for the current address, exactly as
     * PW_PortalIdentityEmailChangeService.start stores one, but sends no email. The scripts use it
     * where the approve email itself is not under test, so a run spends less of the org's small
     * daily email allowance (the sign-in scripts need some of it, RT-03).
     * @param contactId the volunteer
     * @param newEmail the address the change is for
     * @return the raw approve key
     */
    public static String open(Id contactId, String newEmail) {
        String key = PW_Digest.randomUrlValue();
        PW_PortalIdentityEmailChangeSystem.saveChanges(
            new List<PW_Login_Challenge__c>{
                new PW_Login_Challenge__c(
                    PW_Contact__c = contactId,
                    PW_Purpose__c = PW_PortalIdentityEmailChangeSystem.PURPOSE_EMAIL_CHANGE,
                    PW_Stage__c = PW_PortalIdentityEmailChangeService.STAGE_AWAITING_CURRENT,
                    PW_New_Email__c = newEmail,
                    PW_Link_Digest__c = PW_Digest.sha256Hex(key),
                    PW_Expires_At__c = Datetime.now().addMinutes(PW_PortalIdentityEmailChangeService.CHANGE_MINUTES),
                    PW_Attempts__c = 0,
                    PW_Consumed__c = false
                )
            }
        );
        return key;
    }

    /**
     * Gives a Contact's open email change a new known key, keeping its stage, as if the script had
     * read the email the change last sent.
     * @param contactId the volunteer
     * @return the raw key, or null when the Contact has no open email change
     */
    public static String rekey(Id contactId) {
        List<PW_Login_Challenge__c> open = [
            SELECT Id
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :contactId AND PW_Purpose__c = 'Email Change' AND PW_Consumed__c = FALSE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (open.isEmpty()) {
            return null;
        }
        String key = PW_Digest.randomUrlValue();
        open[0].PW_Link_Digest__c = PW_Digest.sha256Hex(key);
        update as system open;
        return key;
    }

    /**
     * Moves a Contact's open email changes past their expiry.
     * @param contactId the volunteer
     */
    public static void expire(Id contactId) {
        List<PW_Login_Challenge__c> open = [
            SELECT Id
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :contactId AND PW_Purpose__c = 'Email Change' AND PW_Consumed__c = FALSE
            WITH SYSTEM_MODE
            LIMIT 200
        ];
        for (PW_Login_Challenge__c change : open) {
            change.PW_Expires_At__c = Datetime.now().addMinutes(-1);
        }
        update as system open;
    }

    /**
     * Describes a Contact's email changes and every place a raw key could leak to, for the scripts
     * to check. Returns stages and counts, never a digest.
     * @param contactId the volunteer
     * @param keys raw keys the script holds
     * @return stage, consumed, and hasNewEmail per change (newest first), the number of
     *   challenges, rate-limit rows, error logs, and Messages that hold any of the keys, and the
     *   number of the Contact's Messages whose body holds a confirm-email link
     */
    public static Map<String, Object> inspect(Id contactId, List<String> keys) {
        List<Map<String, Object>> changes = new List<Map<String, Object>>();
        for (PW_Login_Challenge__c change : [
            SELECT PW_Stage__c, PW_Consumed__c, PW_New_Email__c
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :contactId AND PW_Purpose__c = 'Email Change'
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 50
        ]) {
            changes.add(
                new Map<String, Object>{
                    'stage' => change.PW_Stage__c,
                    'consumed' => change.PW_Consumed__c,
                    'hasNewEmail' => change.PW_New_Email__c != null
                }
            );
        }
        String challenges = JSON.serialize(
            [
                SELECT PW_Link_Digest__c, PW_Email_Digest__c, PW_Otp_Digest__c, PW_New_Email__c
                FROM PW_Login_Challenge__c
                WITH SYSTEM_MODE
                LIMIT 2000
            ]
        );
        String buckets = JSON.serialize(
            [SELECT PW_Bucket_Digest__c FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE LIMIT 2000]
        );
        String logs = JSON.serialize(
            [SELECT PW_Message__c, PW_Stack__c, PW_Context_Id__c FROM PW_Error_Log__c WITH SYSTEM_MODE LIMIT 2000]
        );
        String messages = JSON.serialize(
            [SELECT PW_Subject__c, PW_Body__c FROM PW_Message__c WITH SYSTEM_MODE LIMIT 2000]
        );
        Map<String, Integer> holding = new Map<String, Integer>{
            'challenges' => 0,
            'buckets' => 0,
            'logs' => 0,
            'messages' => 0
        };
        for (String key : keys) {
            holding.put('challenges', holding.get('challenges') + (challenges.contains(key) ? 1 : 0));
            holding.put('buckets', holding.get('buckets') + (buckets.contains(key) ? 1 : 0));
            holding.put('logs', holding.get('logs') + (logs.contains(key) ? 1 : 0));
            holding.put('messages', holding.get('messages') + (messages.contains(key) ? 1 : 0));
        }
        // A key the script does not know, such as one Messaging stored with the email it sent.
        Integer confirmLinks = 0;
        for (PW_Message__c message : [
            SELECT PW_Body__c
            FROM PW_Message__c
            WHERE PW_Contact__c = :contactId OR PW_Related_Record_Id__c = :contactId
            WITH SYSTEM_MODE
            LIMIT 2000
        ]) {
            confirmLinks += message.PW_Body__c?.contains('/confirm-email#link=') == true ? 1 : 0;
        }
        holding.put('messagesWithConfirmLinks', confirmLinks);
        return new Map<String, Object>{ 'changes' => changes, 'holding' => holding };
    }
}
