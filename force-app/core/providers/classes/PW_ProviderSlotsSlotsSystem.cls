/**
 * System-mode reads for the Slots part of the Provider Slots service.
 *
 * Why system mode and without sharing: the portal's Give button asks for the donation link as the
 * site guest user, who has no access to Provider Adapters; and whether a named Flow is active is
 * setup data most staff cannot query. Nothing here returns records: only the Give Link text and
 * which Flow names are active.
 */
public without sharing class PW_ProviderSlotsSlotsSystem {
    private static final String DONATION_SLOT = 'Donation';

    /**
     * The active Donation adapter's Give Link.
     * @return the link, or null when no active Donation adapter has one
     */
    public static String giveLink() {
        return giveLinkFrom(PW_Provider_Adapter__mdt.getAll().values());
    }

    /**
     * The Give Link of the first active Donation adapter that has one.
     * @param adapters the adapters to look through
     * @return the link, or null
     */
    @TestVisible
    private static String giveLinkFrom(List<PW_Provider_Adapter__mdt> adapters) {
        for (PW_Provider_Adapter__mdt adapter : adapters) {
            if (
                adapter.PW_Slot__c == DONATION_SLOT &&
                adapter.PW_Active__c &&
                String.isNotBlank(adapter.PW_Give_Url__c)
            ) {
                return adapter.PW_Give_Url__c;
            }
        }
        return null;
    }

    /**
     * Which of the named Flows exist and are active.
     * @param apiNames Flow API names
     * @return the API names of the active Flows, lower case
     */
    public static Set<String> activeFlows(Set<String> apiNames) {
        Set<String> active = new Set<String>();
        if (apiNames.isEmpty()) {
            return active;
        }
        for (FlowDefinitionView flow : [
            SELECT ApiName
            FROM FlowDefinitionView
            WHERE ApiName IN :apiNames AND IsActive = TRUE
            WITH SYSTEM_MODE
            LIMIT 200
        ]) {
            active.add(flow.ApiName.toLowerCase());
        }
        return active;
    }
}
