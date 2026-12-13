/**
 * Every query of the Payments part of the ProviderSlots service that runs as the person calling.
 * Bind variables only, `WITH USER_MODE`.
 */
public inherited sharing class PW_ProviderSlotsPaymentsSelector {
    /**
     * The Payments a provider's results point to, with the registration and event each is for.
     * @param requestIds the Correlation IDs the results brought back
     * @return the matching Payments
     */
    public List<PW_Payment__c> selectByRequestIds(Set<String> requestIds) {
        return [
            SELECT
                Id,
                PW_Status__c,
                PW_Amount__c,
                PW_Contact__c,
                PW_Request_Id__c,
                PW_Provider_Ref__c,
                PW_Registration__c,
                PW_Registration__r.PW_Registrant__c,
                PW_Registration__r.PW_Status__c,
                PW_Registration__r.PW_Payment_Ref__c,
                PW_Registration__r.PW_Event__r.Name
            FROM PW_Payment__c
            WHERE PW_Request_Id__c IN :requestIds
            WITH USER_MODE
            LIMIT 200
        ];
    }
}
