/**
 * Every query for sending provider requests. Only `PW_ProviderSlotsRequestsSystem` calls it, as the
 * Automated Process user or the user who scheduled the hourly job;
 * neither holds access to Outgoing Provider Requests or to every record a request is about, so
 * these queries run in system mode. Each one filters by the Ids it is given or by Sent On.
 */
public inherited sharing class PW_ProviderSlotsRequestsSelector {
    // A row saved before Kind existed has none, and is a provider request.
    private static final String PROVIDER_REQUEST = 'Provider Request';

    /**
     * Reads the given provider requests (Kind Provider Request, or none) that have not been sent,
     * and locks them so two runs cannot send the same request. Portwood event rows are left to
     * `selectUnsentEventsForUpdate`.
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
            WHERE Id IN :requestIds AND PW_Sent_On__c = NULL AND (PW_Kind__c = NULL OR PW_Kind__c = :PROVIDER_REQUEST)
            WITH SYSTEM_MODE
            LIMIT 200
            FOR UPDATE
        ];
    }

    /**
     * Reads the given Portwood event rows (Kind Application Submitted) that have not been sent, and
     * locks them so two runs cannot publish the same event (A39).
     * @param requestIds the rows
     * @return the unsent event rows, with their Record ID and details
     */
    public List<PW_Provider_Outbox__c> selectUnsentEventsForUpdate(Set<Id> requestIds) {
        return [
            SELECT Id, PW_Record_Id__c, PW_Payload_Json__c
            FROM PW_Provider_Outbox__c
            WHERE Id IN :requestIds AND PW_Sent_On__c = NULL AND PW_Kind__c = :PW_OutboxEvents.APPLICATION_SUBMITTED
            WITH SYSTEM_MODE
            LIMIT 200
            FOR UPDATE
        ];
    }

    /**
     * The requests still unsent that were saved before a time, for the hourly retry.
     * @param savedBefore only requests saved before this time
     * @param max the most to answer
     * @return them, with their Send Attempts, oldest first
     */
    public List<PW_Provider_Outbox__c> selectUnsentSavedBefore(Datetime savedBefore, Integer max) {
        return [
            SELECT Id, PW_Attempts__c
            FROM PW_Provider_Outbox__c
            WHERE PW_Sent_On__c = NULL AND CreatedDate < :savedBefore
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
            LIMIT :max
        ];
    }

    /**
     * The unsent requests, oldest first.
     * @param max the most to answer
     * @return them
     */
    public List<PW_Provider_Outbox__c> selectUnsent(Integer max) {
        return [
            SELECT Id
            FROM PW_Provider_Outbox__c
            WHERE PW_Sent_On__c = NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
            LIMIT :max
        ];
    }

    /**
     * Reads the Payments the requests are about.
     * @param paymentIds the Payments
     * @return them, with their Request ID and status
     */
    public List<PW_Payment__c> selectPayments(Set<Id> paymentIds) {
        if (paymentIds.isEmpty()) {
            return new List<PW_Payment__c>();
        }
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
        if (checkIds.isEmpty()) {
            return new List<PW_Background_Check__c>();
        }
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
        if (payoutIds.isEmpty()) {
            return new List<PW_Payout__c>();
        }
        return [
            SELECT Id, PW_Request_Id__c, PW_Status__c
            FROM PW_Payout__c
            WHERE Id IN :payoutIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }
}
