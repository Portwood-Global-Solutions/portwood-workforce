/**
 * The Sharing part of the Chapters service (score/contracts/chapters.yaml): each chapter's public
 * group, whose only member is its Chapter Coordinator, and the shares that give the group the
 * chapter's records. Chapters are read in user mode through PW_ChaptersSharingSelector; groups,
 * members, and shares are written through PW_ChaptersSharingSystem. Group members are setup records
 * that may not change in the same transaction as other records, so recalculateSharing makes the
 * groups and points the chapters at them, then PW_ChapterMembersJob brings the members in step in
 * its own transaction.
 */
public with sharing class PW_ChaptersSharingService implements PW_IChaptersSharingService {
    private static final Integer MAX_IDS = 200;
    private static final String GROUP_PREFIX = 'PW_Chapter_';

    private final PW_ChaptersSharingSelector selector = new PW_ChaptersSharingSelector();

    /**
     * Makes any missing chapter groups, points each chapter at its group, and queues the job that
     * keeps each group's only member the chapter's active coordinator.
     * @param chapterIds up to 200 chapters
     * @return how many chapters were brought in step
     */
    public Integer recalculateSharing(List<Id> chapterIds) {
        Set<Id> ids = checkedIds(chapterIds);
        List<PW_Chapter__c> chapters = selector.chaptersById(ids);
        if (chapters.isEmpty()) {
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
     * Makes each chapter group's only member the chapter's active coordinator. Runs in a transaction
     * with no other record changes (setup records).
     * @param chapterIds the chapters
     * @return how many members were removed or added
     */
    public Integer syncMembers(List<Id> chapterIds) {
        Map<Id, Id> coordinatorByGroup = new Map<Id, Id>();
        for (PW_Chapter__c chapter : selector.chaptersById(checkedIds(chapterIds))) {
            String groupId = chapter.PW_Sharing_Group_Id__c;
            if (groupId instanceof Id) {
                coordinatorByGroup.put(
                    (Id) groupId,
                    chapter.PW_Coordinator__r?.IsActive == true ? chapter.PW_Coordinator__c : null
                );
            }
        }
        List<GroupMember> stale = new List<GroupMember>();
        Set<Id> present = new Set<Id>();
        for (GroupMember member : PW_ChaptersSharingSystem.membersOf(coordinatorByGroup.keySet())) {
            if (member.UserOrGroupId == coordinatorByGroup.get(member.GroupId)) {
                present.add(member.GroupId);
            } else {
                stale.add(member);
            }
        }
        List<GroupMember> added = new List<GroupMember>();
        for (Id groupId : coordinatorByGroup.keySet()) {
            if (coordinatorByGroup.get(groupId) != null && !present.contains(groupId)) {
                added.add(new GroupMember(GroupId = groupId, UserOrGroupId = coordinatorByGroup.get(groupId)));
            }
        }
        PW_ChaptersSharingSystem.replaceMembers(stale, added);
        return stale.size() + added.size();
    }

    /**
     * Shares each record with its chapter's group and removes Portwood's shares with any other
     * chapter.
     * @param recordIds up to 200 Programs, Time Entries, Applications, Placements, or Team Day Requests;
     * Contacts are accepted and left to CHP-008
     * @return how many shares were written or removed
     */
    public Integer shareChapterRecords(List<Id> recordIds) {
        Map<Schema.SObjectType, Set<Id>> byType = PW_ChaptersSharingPlan.byType(checkedIds(recordIds));
        if (byType.isEmpty()) {
            return 0;
        }
        Map<Id, Id> groupByChapter = selector.groupByChapter();
        PW_ChaptersSharingPlan plan = new PW_ChaptersSharingPlan(groupByChapter);
        for (Schema.SObjectType recordType : byType.keySet()) {
            plan.plan(PW_ChaptersSharingSystem.recordsWithShares(recordType, byType.get(recordType)));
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

    private static Set<Id> checkedIds(List<Id> ids) {
        Set<Id> checked = ids == null ? new Set<Id>() : new Set<Id>(ids);
        checked.remove(null);
        if (checked.size() > MAX_IDS) {
            throw new PW_Exception('More than 200 Ids').withLabelKey('PW_Error_Too_Many');
        }
        return checked;
    }
}
