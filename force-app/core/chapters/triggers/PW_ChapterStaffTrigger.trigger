/**
 * Refuses Chapter Staff with no user or a user already on the chapter's staff, and queues the job
 * that brings the chapter groups in step. Logic lives in PW_ChapterStaffTriggerHandler.
 */
trigger PW_ChapterStaffTrigger on PW_Chapter_Staff__c(
    before insert,
    before update,
    after insert,
    after update,
    after delete,
    after undelete
) {
    new PW_ChapterStaffTriggerHandler().run();
}
