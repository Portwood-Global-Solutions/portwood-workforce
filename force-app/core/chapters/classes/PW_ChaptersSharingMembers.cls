/**
 * Works out who belongs in the chapter groups and the all-staff group, and brings their members in
 * step. A chapter's group holds its active Chapter Coordinator and its active Chapter Staff users; the
 * PW_All_Staff group holds every active user with an org-wide staff permission set group, never a user
 * who holds only PW_Chapter_Coordinator. Anyone else in these groups is removed.
 */
public inherited sharing class PW_ChaptersSharingMembers {
    private static final List<String> STAFF_GROUPS = new List<String>{
        'PW_Admin',
        'PW_Coordinator',
        'PW_Shift_Lead',
        'PW_Event_Staff',
        'PW_Safety_Officer'
    };
    private final Map<Id, Set<Id>> wanted = new Map<Id, Set<Id>>();

    /**
     * The org-wide staff permission set groups, whose users are national staff and members of
     * PW_All_Staff. listChapters (CHP-013) reads them here so the two rules cannot drift.
     * @return a copy of the group developer names
     */
    public static List<String> staffGroups() {
        return new List<String>(STAFF_GROUPS);
    }

    /**
     * Adds the chapters' groups, each with its coordinator and staff.
     * @param chapters chapters with PW_Sharing_Group_Id__c and PW_Coordinator__r.IsActive
     */
    public void addChapters(List<PW_Chapter__c> chapters) {
        Map<Id, Set<Id>> staff = PW_ChaptersSharingSystem.staffUsers(new Map<Id, PW_Chapter__c>(chapters).keySet());
        for (PW_Chapter__c chapter : chapters) {
            String groupId = chapter.PW_Sharing_Group_Id__c;
            if (groupId instanceof Id) {
                Set<Id> users = staff.containsKey(chapter.Id) ? staff.get(chapter.Id) : new Set<Id>();
                if (chapter.PW_Coordinator__r?.IsActive == true) {
                    users.add(chapter.PW_Coordinator__c);
                }
                wanted.put((Id) groupId, users);
            }
        }
    }

    /**
     * Adds the all-staff group with every org-wide staff user.
     */
    public void addAllStaff() {
        Group allStaff = PW_ChaptersSharingSystem.groupsNamed(
                new Set<String>{ PW_ChaptersSharingSystem.ALL_STAFF_GROUP }
            )
            .get(PW_ChaptersSharingSystem.ALL_STAFF_GROUP);
        if (allStaff != null) {
            wanted.put(allStaff.Id, PW_ChaptersSharingSystem.usersWithGroups(STAFF_GROUPS));
        }
    }

    /**
     * Removes members nobody wants and adds the missing ones.
     * @return how many members were removed or added
     */
    public Integer apply() {
        List<GroupMember> stale = new List<GroupMember>();
        for (GroupMember member : PW_ChaptersSharingSystem.membersOf(wanted.keySet())) {
            if (!wanted.get(member.GroupId).remove(member.UserOrGroupId)) {
                stale.add(member);
            }
        }
        List<GroupMember> added = new List<GroupMember>();
        for (Id groupId : wanted.keySet()) {
            for (Id userId : wanted.get(groupId)) {
                added.add(new GroupMember(GroupId = groupId, UserOrGroupId = userId));
            }
        }
        PW_ChaptersSharingSystem.replaceMembers(stale, added);
        return stale.size() + added.size();
    }
}
