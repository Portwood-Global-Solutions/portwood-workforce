/**
 * Queues new Background Checks and those moved to another chapter for sharing (A23, A29, PW_SharingTriggerSupport).
 */
trigger PW_BackgroundCheckSharing on PW_Background_Check__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
