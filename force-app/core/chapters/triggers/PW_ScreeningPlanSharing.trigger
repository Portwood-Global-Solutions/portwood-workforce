/**
 * Queues new Screening Plans and those moved to another chapter for sharing (A23, PW_SharingTriggerSupport).
 */
trigger PW_ScreeningPlanSharing on PW_Screening_Plan__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
