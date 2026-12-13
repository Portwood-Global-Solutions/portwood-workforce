/**
 * Record access for the Chapters service's public and portal operations: the active chapters anyone
 * may follow, and the signed-in volunteer's own Chapter Follow records.
 *
 * Why system mode and without sharing: portal requests run as the site guest user (small org mode)
 * or a portal user, who hold no access to Chapters or Chapter Follows by design (see the guest-safe
 * endpoint standards). Only PW_ChaptersCoreService calls this class. The public read returns only
 * active chapters' names and regions; every follow read and write is filtered to the Contact that
 * PW_IdentityResolver resolved, and chapter Ids from the browser are checked against active chapters
 * here before anything is written.
 */
public without sharing class PW_ChaptersCoreSystem {
    /**
     * Reads the chapters anyone may see and follow.
     * @return the active chapters, by name
     */
    public static List<PW_Chapter__c> activeChapters() {
        return [
            SELECT Id, Name, PW_Region__c
            FROM PW_Chapter__c
            WHERE PW_Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY Name
            LIMIT 1000
        ];
    }

    /**
     * Reads some active chapters by Id.
     * @param chapterIds chapter Ids from the browser
     * @return the ones that are active chapters, by Id
     */
    public static Map<Id, PW_Chapter__c> activeChaptersById(Set<Id> chapterIds) {
        return new Map<Id, PW_Chapter__c>(
            [
                SELECT Id, Name, PW_Region__c
                FROM PW_Chapter__c
                WHERE Id IN :chapterIds AND PW_Active__c = TRUE
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Reads a volunteer's Chapter Follow records, with each chapter's name and region.
     * @param contactId the signed-in volunteer's Contact
     * @return their follows, by chapter name
     */
    public static List<PW_Chapter_Follow__c> followsOf(Id contactId) {
        return [
            SELECT Id, PW_Chapter__c, PW_Chapter__r.Name, PW_Chapter__r.PW_Region__c, PW_Chapter__r.PW_Active__c
            FROM PW_Chapter_Follow__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Chapter__r.Name
        ];
    }

    /**
     * Removes and adds a volunteer's Chapter Follow records.
     * @param stale the follows to remove
     * @param added the follows to add, already checked against active chapters
     */
    public static void replaceFollows(List<PW_Chapter_Follow__c> stale, List<PW_Chapter_Follow__c> added) {
        if (!stale.isEmpty()) {
            Database.delete(stale, AccessLevel.SYSTEM_MODE);
        }
        if (!added.isEmpty()) {
            Database.insert(added, AccessLevel.SYSTEM_MODE);
        }
    }
}
