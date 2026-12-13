/**
 * The Sharing part of the Chapters service (score/contracts/chapters.yaml): each chapter's public
 * group, whose members are its Chapter Coordinator and its Chapter Staff, the PW_All_Staff group of
 * org-wide staff, and the shares that give these groups records (option A). While Chapters is off only
 * the all-staff part runs, and no call answers PW_Error_Feature_Off. Chapters are read in user mode through PW_ChaptersSharingSelector; groups,
 * members, and shares are written through PW_ChaptersSharingSystem. Group members are setup records
 * that may not change in the same transaction as other records, so recalculateSharing makes the
 * groups and points the chapters at them, then PW_ChapterMembersJob brings the members in step in
 * its own transaction.
 */
public with sharing class PW_ChaptersSharingService implements PW_IChaptersSharingService {
    private static final Integer MAX_IDS = 200;
    private static final String GROUP_PREFIX = 'PW_Chapter_';

    @TestVisible
    private static Boolean chaptersOnOverride;

    private final PW_ChaptersSharingSelector selector = new PW_ChaptersSharingSelector();

    /**
     * Makes any missing chapter groups, points each chapter at its group, and queues the job that
     * brings the chapter groups' and the all-staff group's members in step. While Chapters is off it
     * queues only the all-staff part.
     * @param chapterIds up to 200 chapters
     * @return how many chapters were brought in step (none while Chapters is off)
     */
    public Integer recalculateSharing(List<Id> chapterIds) {
        Set<Id> ids = checkedIds(chapterIds);
        List<PW_Chapter__c> chapters = chaptersOn() ? selector.chaptersById(ids) : new List<PW_Chapter__c>();
        if (chapters.isEmpty()) {
            PW_ChapterMembersJob.syncMembersLater(new List<Id>());
            return 0;
        }
        Set<String> names = new Set<String>();
        for (PW_Chapter__c chapter : chapters) {
            names.add(GROUP_PREFIX + chapter.Id);
        }
        Map<String, Group> groups = PW_ChaptersSharingSystem.groupsNamed(names);
        List<Group> newGroups = new List<Group>();
        for (PW_Chapter__c chapter : chapters) {
            if (!groups.containsKey(GROUP_PREFIX + chapter.Id)) {
                Group made = new Group(
                    Name = ('Chapter ' + chapter.Name).left(40),
                    DeveloperName = GROUP_PREFIX + chapter.Id,
                    Type = 'Regular'
                );
                groups.put(made.DeveloperName, made);
                newGroups.add(made);
            }
        }
        PW_ChaptersSharingSystem.saveGroups(newGroups, new List<PW_Chapter__c>());
        List<PW_Chapter__c> moved = new List<PW_Chapter__c>();
        for (PW_Chapter__c chapter : chapters) {
            Id groupId = groups.get(GROUP_PREFIX + chapter.Id).Id;
            if (chapter.PW_Sharing_Group_Id__c != String.valueOf(groupId)) {
                moved.add(new PW_Chapter__c(Id = chapter.Id, PW_Sharing_Group_Id__c = groupId));
            }
        }
        PW_ChaptersSharingSystem.saveGroups(new List<Group>(), moved);
        PW_ChapterMembersJob.syncMembersLater(new List<Id>(ids));
        return chapters.size();
    }

    /**
     * Brings the chapters' groups (active coordinator and Chapter Staff) and the all-staff group (users
     * with an org-wide staff permission set group) in step. Runs in a transaction with no other record
     * changes (setup records). While Chapters is off only the all-staff group is kept.
     * @param chapterIds the chapters
     * @return how many members were removed or added
     */
    public Integer syncMembers(List<Id> chapterIds) {
        PW_ChaptersSharingMembers members = new PW_ChaptersSharingMembers();
        if (chaptersOn()) {
            members.addChapters(selector.chaptersById(checkedIds(chapterIds)));
        }
        members.addAllStaff();
        return members.apply();
    }

    /**
     * Shares each record with its chapter's group, or with PW_All_Staff when it has no chapter or
     * Chapters is off, and removes every other Portwood share on it.
     * @param recordIds up to 200 Programs, Contacts, Time Entries, Applications, Placements, or Team Day
     * Requests; volunteer Contacts are shared through PW_ChaptersSharingPeople
     * @return how many shares were written or removed
     */
    public Integer shareChapterRecords(List<Id> recordIds) {
        Map<Schema.SObjectType, Set<Id>> byType = PW_ChaptersSharingPlan.byType(checkedIds(recordIds));
        if (byType.isEmpty()) {
            return 0;
        }
        Group allStaff = PW_ChaptersSharingSystem.groupsNamed(
                new Set<String>{ PW_ChaptersSharingSystem.ALL_STAFF_GROUP }
            )
            .get(PW_ChaptersSharingSystem.ALL_STAFF_GROUP);
        Map<Id, Id> groupByChapter = selector.groupByChapter();
        Map<Id, Id> targets = chaptersOn() ? groupByChapter : null;
        PW_ChaptersSharingPlan plan = new PW_ChaptersSharingPlan(targets, allStaff?.Id);
        Set<Id> people = byType.remove(Contact.SObjectType);
        for (Schema.SObjectType recordType : byType.keySet()) {
            plan.plan(PW_ChaptersSharingSystem.recordsWithShares(recordType, byType.get(recordType)));
        }
        if (people != null) {
            Set<Id> portwoodGroups = new Set<Id>(groupByChapter.values());
            portwoodGroups.add(allStaff?.Id);
            portwoodGroups.remove(null);
            new PW_ChaptersSharingPeople(targets, allStaff?.Id).plan(people, portwoodGroups, plan);
        }
        return PW_ChaptersSharingSystem.replaceShares(plan.stale, plan.added);
    }

    /**
     * Shares records soon instead of at the nightly run: the first call of a transaction queues its one
     * PW_ChapterSharingQueue run, which calls shareChapterRecords for them. A later call in the same
     * transaction, or one with no Queueable left, queues nothing and answers 0; the nightly run shares
     * those records.
     * @param recordIds up to 200 records just made or moved to another chapter
     * @return how many records were queued
     */
    public Integer queueSharing(List<Id> recordIds) {
        Set<Id> ids = checkedIds(recordIds);
        return ids.isEmpty() ? 0 : PW_ChapterSharingQueue.add(ids);
    }

    /**
     * Whether the chapters feature is on (Portwood Settings, Chapters On).
     * @return true when chapter groups share records
     */
    @TestVisible
    private static Boolean chaptersOn() {
        if (chaptersOnOverride != null) {
            return chaptersOnOverride;
        }
        return PW_Settings__mdt.getInstance('Default')?.PW_Chapters_Enabled__c == true;
    }

    private static Set<Id> checkedIds(List<Id> ids) {
        Set<Id> checked = ids == null ? new Set<Id>() : new Set<Id>(ids);
        checked.remove(null);
        if (checked.size() > MAX_IDS) {
            throw new PW_Exception('More than 200 Ids').withLabelKey('PW_Error_Too_Many');
        }
        return checked;
    }
}
