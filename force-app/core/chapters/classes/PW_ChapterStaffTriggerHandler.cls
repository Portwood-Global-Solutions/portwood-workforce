/**
 * Handles Chapter Staff (option A). Before a save it refuses, row by row and in bulk, a record with no
 * user (PW_Error_Chp_Staff_No_User) and a second record for the same chapter and user, in the same
 * save or already saved (PW_Error_Chp_Staff_Duplicate); the field cannot be required in metadata, so
 * the handler enforces it. After any change it queues PW_ChapterStaffSyncJob once per transaction
 * for the chapters touched, because group members are setup records that change in their own
 * transaction; later saves in the same transaction wait for the nightly run.
 */
public with sharing class PW_ChapterStaffTriggerHandler extends PW_TriggerHandler {
    /**
     * Refuses blank users and duplicate pairs.
     * @param records Trigger.new
     */
    protected override void beforeInsert(List<SObject> records) {
        refuseBadRows((List<PW_Chapter_Staff__c>) records);
    }

    /**
     * Refuses blank users and duplicate pairs.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected override void beforeUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        refuseBadRows((List<PW_Chapter_Staff__c>) records);
    }

    /**
     * Queues the group sync for the new staff's chapters.
     * @param records Trigger.new
     */
    protected override void afterInsert(List<SObject> records) {
        PW_ChapterStaffSyncJob.queue(chaptersOf(records));
    }

    /**
     * Queues the group sync for the old and new chapters.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected override void afterUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        Set<Id> chapterIds = chaptersOf(records);
        chapterIds.addAll(chaptersOf(oldMap.values()));
        PW_ChapterStaffSyncJob.queue(chapterIds);
    }

    /**
     * Queues the group sync for the removed staff's chapters.
     * @param oldMap Trigger.oldMap
     */
    protected override void afterDelete(Map<Id, SObject> oldMap) {
        PW_ChapterStaffSyncJob.queue(chaptersOf(oldMap.values()));
    }

    /**
     * Queues the group sync for the restored staff's chapters.
     * @param records Trigger.new
     */
    protected override void afterUndelete(List<SObject> records) {
        PW_ChapterStaffSyncJob.queue(chaptersOf(records));
    }

    private static void refuseBadRows(List<PW_Chapter_Staff__c> records) {
        Map<String, PW_Chapter_Staff__c> byPair = new Map<String, PW_Chapter_Staff__c>();
        for (PW_Chapter_Staff__c staff : records) {
            String pair = '' + staff.PW_Chapter__c + staff.PW_User__c;
            if (staff.PW_User__c == null) {
                staff.addError(PW_Chapter_Staff__c.PW_User__c, System.Label.PW_Error_Chp_Staff_No_User);
            } else if (byPair.containsKey(pair)) {
                staff.addError(PW_Chapter_Staff__c.PW_User__c, System.Label.PW_Error_Chp_Staff_Duplicate);
            } else {
                byPair.put(pair, staff);
            }
        }
        refuseSavedPairs(byPair);
    }

    private static void refuseSavedPairs(Map<String, PW_Chapter_Staff__c> byPair) {
        Set<Id> chapterIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (PW_Chapter_Staff__c staff : byPair.values()) {
            chapterIds.add(staff.PW_Chapter__c);
            userIds.add(staff.PW_User__c);
        }
        for (PW_Chapter_Staff__c saved : new PW_ChaptersSharingSelector().staffPairs(chapterIds, userIds)) {
            PW_Chapter_Staff__c staff = byPair.get('' + saved.PW_Chapter__c + saved.PW_User__c);
            if (staff != null && staff.Id != saved.Id) {
                staff.addError(PW_Chapter_Staff__c.PW_User__c, System.Label.PW_Error_Chp_Staff_Duplicate);
            }
        }
    }

    private static Set<Id> chaptersOf(List<SObject> records) {
        Set<Id> chapterIds = new Set<Id>();
        for (PW_Chapter_Staff__c staff : (List<PW_Chapter_Staff__c>) records) {
            chapterIds.add(staff.PW_Chapter__c);
        }
        return chapterIds;
    }
}
