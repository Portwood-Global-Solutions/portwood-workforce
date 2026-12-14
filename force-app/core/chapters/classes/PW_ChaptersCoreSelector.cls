/**
 * Staff queries for the Chapters service: chapters, their coordinators, and the numbers on each
 * chapter's scorecard. Every query runs in user mode with bind variables, so a chapter coordinator
 * counts only the volunteers, programs, and shifts their chapter's sharing gives them.
 */
public inherited sharing class PW_ChaptersCoreSelector {
    private static final String APPROVED = 'Approved';

    /**
     * Reads users who may coordinate a chapter.
     * @param userIds the user Ids
     * @return the users, by Id
     */
    public Map<Id, User> usersById(Set<Id> userIds) {
        return new Map<Id, User>([SELECT Id, Name, IsActive FROM User WHERE Id IN :userIds WITH USER_MODE]);
    }

    /**
     * Reads chapters by Id.
     * @param chapterIds the chapter Ids
     * @return the chapters the running user can see, by Id
     */
    public Map<Id, PW_Chapter__c> chaptersById(Set<Id> chapterIds) {
        return new Map<Id, PW_Chapter__c>(
            [
                SELECT Id, Name, PW_Region__c, PW_Coordinator__c, PW_Coordinator__r.Name, PW_Active__c
                FROM PW_Chapter__c
                WHERE Id IN :chapterIds
                WITH USER_MODE
            ]
        );
    }

    /**
     * Reads the chapters on the scorecard, by name.
     * @param userId when set, only the chapters this user coordinates or is on the Chapter Staff of; when
     * null, every chapter
     * @return the chapters
     */
    public List<PW_Chapter__c> scorecardChapters(Id userId) {
        if (userId == null) {
            return [
                SELECT Id, Name, PW_Region__c, PW_Coordinator__c, PW_Coordinator__r.Name
                FROM PW_Chapter__c
                WITH USER_MODE
                ORDER BY Name
                LIMIT 1000
            ];
        }
        List<PW_Chapter__c> own = new List<PW_Chapter__c>();
        for (PW_Chapter__c chapter : [
            SELECT
                Id,
                Name,
                PW_Region__c,
                PW_Coordinator__c,
                PW_Coordinator__r.Name,
                (SELECT Id FROM PW_Staff__r WHERE PW_User__c = :userId LIMIT 1)
            FROM PW_Chapter__c
            WITH USER_MODE
            ORDER BY Name
            LIMIT 1000
        ]) {
            if (chapter.PW_Coordinator__c == userId || !chapter.PW_Staff__r.isEmpty()) {
                own.add(chapter);
            }
        }
        return own;
    }

    /**
     * Counts the volunteers in each chapter.
     * @param chapterIds the chapters
     * @return the count by chapter
     */
    public Map<Id, Decimal> volunteerCounts(Set<Id> chapterIds) {
        return totals(
            [
                SELECT PW_Chapter__c chapterId, COUNT(Id) total
                FROM Contact
                WHERE PW_Chapter__c IN :chapterIds
                WITH USER_MODE
                GROUP BY PW_Chapter__c
            ]
        );
    }

    /**
     * Counts the programs in each chapter.
     * @param chapterIds the chapters
     * @return the count by chapter
     */
    public Map<Id, Decimal> programCounts(Set<Id> chapterIds) {
        return totals(
            [
                SELECT PW_Chapter__c chapterId, COUNT(Id) total
                FROM PW_Program__c
                WHERE PW_Chapter__c IN :chapterIds
                WITH USER_MODE
                GROUP BY PW_Chapter__c
            ]
        );
    }

    /**
     * Adds up the Approved hours of each chapter's volunteers on shifts in a range.
     * @param chapterIds the chapters
     * @param window the first and last moments of the range
     * @return the hours by chapter
     */
    public Map<Id, Decimal> approvedHours(Set<Id> chapterIds, List<Datetime> window) {
        Datetime startAt = window[0];
        Datetime endAt = window[1];
        return totals(
            [
                SELECT PW_Contact__r.PW_Chapter__c chapterId, SUM(PW_Hours__c) total
                FROM PW_Assignment__c
                WHERE
                    PW_Contact__r.PW_Chapter__c IN :chapterIds
                    AND PW_Hours_Status__c = :APPROVED
                    AND PW_Shift__r.PW_Start__c >= :startAt
                    AND PW_Shift__r.PW_Start__c <= :endAt
                WITH USER_MODE
                GROUP BY PW_Contact__r.PW_Chapter__c
            ]
        );
    }

    /**
     * Adds up the spots filled and the people needed on each chapter's shifts in a range.
     * @param chapterIds the chapters
     * @param window the first and last moments of the range
     * @return rows with chapterId, filled, and needed
     */
    public List<AggregateResult> shiftFill(Set<Id> chapterIds, List<Datetime> window) {
        Datetime startAt = window[0];
        Datetime endAt = window[1];
        return [
            SELECT
                PW_Role__r.PW_Program__r.PW_Chapter__c chapterId,
                SUM(PW_Filled__c) filled,
                SUM(PW_Capacity__c) needed
            FROM PW_Shift__c
            WHERE
                PW_Role__r.PW_Program__r.PW_Chapter__c IN :chapterIds
                AND PW_Start__c >= :startAt
                AND PW_Start__c <= :endAt
            WITH USER_MODE
            GROUP BY PW_Role__r.PW_Program__r.PW_Chapter__c
        ];
    }

    private static Map<Id, Decimal> totals(List<AggregateResult> rows) {
        Map<Id, Decimal> byChapter = new Map<Id, Decimal>();
        for (AggregateResult row : rows) {
            byChapter.put((Id) row.get('chapterId'), (Decimal) row.get('total'));
        }
        return byChapter;
    }
}
