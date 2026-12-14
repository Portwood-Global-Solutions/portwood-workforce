/**
 * Queues new Screening Progress records and those moved to another chapter for sharing (A23, PW_SharingTriggerSupport).
 */
trigger PW_VolunteerScreeningSharing on PW_Volunteer_Screening__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
