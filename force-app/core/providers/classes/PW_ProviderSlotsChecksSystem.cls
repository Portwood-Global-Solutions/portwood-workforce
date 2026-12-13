/**
 * Writes the two Background Check fields only Portwood sets: Request ID and Pre-Adverse Notice
 * Sent On.
 *
 * Why system mode: both fields are read-only for every permission set (systemManaged in the
 * score), so no person can forge a Correlation ID or move the start of the adverse-action waiting
 * period. Only `PW_ProviderSlotsChecksService` calls this class, and only after its own user-mode
 * write of the same checks succeeded, so the running user has already shown they may edit each
 * check. Sharing is inherited from that caller; only these two fields are written.
 */
public inherited sharing class PW_ProviderSlotsChecksSystem {
    /**
     * Saves the Correlation ID sent with each check's Provider Request as its Request ID.
     * @param requestIdByCheckId the Correlation ID for each check
     */
    public static void saveRequestIds(Map<Id, String> requestIdByCheckId) {
        List<PW_Background_Check__c> checks = new List<PW_Background_Check__c>();
        for (Id checkId : requestIdByCheckId.keySet()) {
            checks.add(new PW_Background_Check__c(Id = checkId, PW_Request_Id__c = requestIdByCheckId.get(checkId)));
        }
        if (!checks.isEmpty()) {
            Database.update(checks, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Saves the day the pre-adverse notice went out.
     * @param checkId the check
     * @param sentOn the day
     */
    public static void saveNoticeSentOn(Id checkId, Date sentOn) {
        Database.update(
            new PW_Background_Check__c(Id = checkId, PW_Notice_Sent_On__c = sentOn),
            AccessLevel.SYSTEM_MODE
        );
    }
}
