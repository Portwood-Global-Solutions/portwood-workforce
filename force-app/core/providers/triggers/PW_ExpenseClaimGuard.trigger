/**
 * Keeps an Expense Claim's Status, Person, and Date for Portwood code (A32, RT-19 and RT-26). Logic
 * lives in PW_ProviderSlotsGuard, which no trigger setting switches off; the rule is
 * PW_ProviderSlotsStipendsSystem.EXPENSE_CLAIM.
 */
trigger PW_ExpenseClaimGuard on PW_Expense_Claim__c(before insert, before update) {
    PW_ProviderSlotsGuard.check(Trigger.new, Trigger.oldMap, PW_ProviderSlotsStipendsSystem.EXPENSE_CLAIM);
}
