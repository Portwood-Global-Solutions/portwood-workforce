/**
 * Every query for sending provider requests. Only `PW_ProviderSlotsRequestsSystem` and
 * `PW_ProviderRequestJob` call it, as the Automated Process user or the user who scheduled the job;
 * neither holds access to Outgoing Provider Requests or to every record a request is about, so
 * these queries run in system mode. Each one filters by the Ids it is given or by Sent On.
 */
public inherited sharing class PW_ProviderSlotsRequestsSelector {
    /**
     * Reads the given requests that have not been sent, and locks them so two runs cannot send
     * the same request.
     * @param requestIds the requests
     * @return the unsent ones
     */
    public List<PW_Provider_Outbox__c> selectUnsentForUpdate(Set<Id> requestIds) {
        return [
            SELECT
                Id,
                PW_Slot__c,
                PW_Adapter_Name__c,
                PW_Action__c,
                PW_Record_Id__c,
                PW_Correlation_Id__c,
                PW_Payload_Json__c
            FROM PW_Provider_Outbox__c
            WHERE Id IN :requestIds AND PW_Sent_On__c = NULL
            WITH SYSTEM_MODE
            LIMIT 200
            FOR UPDATE
        ];
    }

    /**
     * The requests still unsent that were saved before a time, for the hourly job.
     * @param savedBefore only requests saved before this time
     * @return the query locator
     */
    public Database.QueryLocator unsentSavedBefore(Datetime savedBefore) {
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM PW_Provider_Outbox__c
                WHERE PW_Sent_On__c = NULL AND CreatedDate < :savedBefore
                WITH SYSTEM_MODE
                ORDER BY CreatedDate
            ]
        );
    }

    /**
     * Reads the Payments the requests are about.
     * @param paymentIds the Payments
     * @return them, with their Request ID and status
     */
    public List<PW_Payment__c> selectPayments(Set<Id> paymentIds) {
        return [
            SELECT Id, PW_Request_Id__c, PW_Status__c, PW_Request_Sent_On__c
            FROM PW_Payment__c
            WHERE Id IN :paymentIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }

    /**
     * Reads the Background Checks the requests are about.
     * @param checkIds the checks
     * @return them, with their Request ID and status
     */
    public List<PW_Background_Check__c> selectChecks(Set<Id> checkIds) {
        return [
            SELECT Id, PW_Request_Id__c, PW_Status__c, PW_Requested_On__c
            FROM PW_Background_Check__c
            WHERE Id IN :checkIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }

    /**
     * Reads the Payouts the requests are about.
     * @param payoutIds the payouts
     * @return them, with their Request ID and status
     */
    public List<PW_Payout__c> selectPayouts(Set<Id> payoutIds) {
        return [
            SELECT Id, PW_Request_Id__c, PW_Status__c
            FROM PW_Payout__c
            WHERE Id IN :payoutIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }
}
