/**
 * Queues new Qualifications and those moved to another chapter for sharing (A23, PW_SharingTriggerSupport).
 */
trigger PW_QualificationSharing on PW_Qualification__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
