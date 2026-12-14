/**
 * Queues new Course Enrollments and those moved to another chapter for sharing (A23, PW_SharingTriggerSupport).
 */
trigger PW_CourseEnrollmentSharing on PW_Course_Enrollment__c(after insert, after update) {
    PW_SharingTriggerSupport.queueChanged(Trigger.new, Trigger.oldMap);
}
