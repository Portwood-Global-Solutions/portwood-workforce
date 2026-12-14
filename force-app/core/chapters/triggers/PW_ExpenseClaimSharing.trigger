/**
 * Queues new Expense Claims and those moved to another chapter for sharing (A23, A29, PW_SharingTriggerSupport).
 */
trigger PW_ExpenseClaimSharing on PW_Expense_Claim__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
