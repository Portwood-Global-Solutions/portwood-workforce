/**
 * Keeps a Background Check's Status and Person for Portwood code (A32, RT-27). Logic lives in
 * PW_ProviderSlotsGuard, which no trigger setting switches off.
 */
trigger PW_BackgroundCheckGuard on PW_Background_Check__c(before insert, before update) {
    PW_ProviderSlotsGuard.check(Trigger.new, Trigger.oldMap, PW_ProviderSlotsGuard.BACKGROUND_CHECK);
}
