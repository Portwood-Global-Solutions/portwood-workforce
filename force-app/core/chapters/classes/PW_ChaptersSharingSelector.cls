/**
 * Queries for the Sharing part of the Chapters service: chapters, their coordinators, and their
 * public groups. Chapters are readable by every Portwood user, so these run in user mode with bind
 * variables.
 */
public inherited sharing class PW_ChaptersSharingSelector {
    /**
     * Reads chapters with their coordinator and sharing group.
     * @param chapterIds the chapter Ids
     * @return the chapters
     */
    public List<PW_Chapter__c> chaptersById(Set<Id> chapterIds) {
        return [
            SELECT Id, Name, PW_Coordinator__c, PW_Coordinator__r.IsActive, PW_Sharing_Group_Id__c
            FROM PW_Chapter__c
            WHERE Id IN :chapterIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads every chapter's sharing group.
     * @return the group Id by chapter Id, for chapters that have one
     */
    public Map<Id, Id> groupByChapter() {
        Map<Id, Id> groups = new Map<Id, Id>();
        for (PW_Chapter__c chapter : [
            SELECT Id, PW_Sharing_Group_Id__c
            FROM PW_Chapter__c
            WHERE PW_Sharing_Group_Id__c != NULL
            WITH USER_MODE
            LIMIT 10000
        ]) {
            String groupId = chapter.PW_Sharing_Group_Id__c;
            if (groupId instanceof Id) {
                groups.put(chapter.Id, (Id) groupId);
            }
        }
        return groups;
    }

    /**
     * Chapter Staff records for any of the given chapters and users, to find duplicate pairs.
     * @param chapterIds the chapters
     * @param userIds the users
     * @return the saved staff records
     */
    public List<PW_Chapter_Staff__c> staffPairs(Set<Id> chapterIds, Set<Id> userIds) {
        return [
            SELECT Id, PW_Chapter__c, PW_User__c
            FROM PW_Chapter_Staff__c
            WHERE PW_Chapter__c IN :chapterIds AND PW_User__c IN :userIds
            WITH USER_MODE
        ];
    }
}
