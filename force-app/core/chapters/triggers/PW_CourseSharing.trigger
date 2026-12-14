/**
 * Queues new Courses for sharing with all staff (A23, PW_SharingTriggerSupport).
 */
trigger PW_CourseSharing on PW_Course__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
