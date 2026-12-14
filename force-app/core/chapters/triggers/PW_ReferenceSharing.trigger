/**
 * Queues new References and those moved to another chapter for sharing (A23, PW_SharingTriggerSupport).
 */
trigger PW_ReferenceSharing on PW_Reference__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
