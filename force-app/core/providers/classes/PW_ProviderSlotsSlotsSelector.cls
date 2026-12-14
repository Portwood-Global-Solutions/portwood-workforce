/**
 * Every user-mode query on Provider Adapters (PW_Provider_Adapter__mdt) for the Slots part of the
 * Provider Slots service.
 */
public inherited sharing class PW_ProviderSlotsSlotsSelector {
    /**
     * Reads the active adapters, in user mode, so a user reads only what their access allows.
     * @return the active adapters, by developer name
     */
    public List<PW_Provider_Adapter__mdt> selectActiveAdapters() {
        return [
            SELECT DeveloperName, PW_Slot__c, PW_Adapter_Name__c, PW_Kind__c, PW_Handler_Class__c
            FROM PW_Provider_Adapter__mdt
            WHERE PW_Active__c = TRUE
            WITH USER_MODE
            ORDER BY DeveloperName
        ];
    }
}
