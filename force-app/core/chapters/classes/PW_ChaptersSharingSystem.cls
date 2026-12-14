/**
 * Writes chapter sharing: each chapter's public group and its members (the Chapter Coordinator and
 * the Chapter Staff), the all-staff group's members, and the shares that give these groups records.
 *
 * Why system mode and without sharing: a coordinator who moves a record into another chapter cannot,
 * in user mode, share it with that chapter's group or remove the old chapter's share, and no
 * Portwood permission set grants edit on Group, GroupMember, or the share objects. Only
 * PW_ChaptersSharingService and PW_ChapterSharingJob call this class, with Ids they have checked:
 * records whose own Chapter field names the chapter, and groups named after Portwood chapters. It
 * only touches shares with Portwood's row causes (PW_Chapter_Member__c, PW_All_Staff__c), Manual Contact
 * and Account shares with Portwood's groups (A15: volunteers are private to their owner), groups named
 * PW_Chapter_<chapter Id>, and the packaged PW_All_Staff group. It reads Chapter Staff and permission
 * set assignments in system mode because group membership must follow them whoever triggered the run.
 */
public without sharing class PW_ChaptersSharingSystem {
    /** The Apex sharing reason on every chapter-shared object. */
    public static final String REASON = 'PW_Chapter_Member__c';
    /** Sharing reason of every all-staff share. */
    public static final String ALL_STAFF = 'PW_All_Staff__c';
    /** Developer name of the packaged all-staff group. */
    public static final String ALL_STAFF_GROUP = 'PW_All_Staff';
    private static final List<String> REASONS = new List<String>{ REASON, ALL_STAFF };

    /**
     * Reads chapter groups by developer name.
     * @param names group developer names
     * @return the groups, by developer name
     */
    public static Map<String, Group> groupsNamed(Set<String> names) {
        Map<String, Group> byName = new Map<String, Group>();
        for (Group found : [SELECT Id, DeveloperName FROM Group WHERE DeveloperName IN :names WITH SYSTEM_MODE]) {
            byName.put(found.DeveloperName, found);
        }
        return byName;
    }

    /**
     * Reads the members of some groups.
     * @param groupIds the group Ids
     * @return the members
     */
    public static List<GroupMember> membersOf(Set<Id> groupIds) {
        return [SELECT Id, GroupId, UserOrGroupId FROM GroupMember WHERE GroupId IN :groupIds WITH SYSTEM_MODE];
    }

    /**
     * The active users on each chapter's staff.
     * @param chapterIds the chapters
     * @return user Ids by chapter Id
     */
    public static Map<Id, Set<Id>> staffUsers(Set<Id> chapterIds) {
        Map<Id, Set<Id>> byChapter = new Map<Id, Set<Id>>();
        for (PW_Chapter_Staff__c staff : [
            SELECT PW_Chapter__c, PW_User__c
            FROM PW_Chapter_Staff__c
            WHERE PW_Chapter__c IN :chapterIds AND PW_User__r.IsActive = TRUE
            WITH SYSTEM_MODE
        ]) {
            if (!byChapter.containsKey(staff.PW_Chapter__c)) {
                byChapter.put(staff.PW_Chapter__c, new Set<Id>());
            }
            byChapter.get(staff.PW_Chapter__c).add(staff.PW_User__c);
        }
        return byChapter;
    }

    /**
     * The active users assigned any of the given permission set groups.
     * @param groupNames permission set group developer names
     * @return the user Ids
     */
    public static Set<Id> usersWithGroups(List<String> groupNames) {
        Set<Id> userIds = new Set<Id>();
        for (PermissionSetAssignment assignment : [
            SELECT AssigneeId
            FROM PermissionSetAssignment
            WHERE PermissionSetGroup.DeveloperName IN :groupNames AND Assignee.IsActive = TRUE
            WITH SYSTEM_MODE
        ]) {
            userIds.add(assignment.AssigneeId);
        }
        return userIds;
    }

    /**
     * The org's Contact default: None (Private), Read, Edit, or ControlledByParent.
     * @return Organization.DefaultContactAccess
     */
    public static String contactDefault() {
        return [SELECT DefaultContactAccess FROM Organization WITH SYSTEM_MODE LIMIT 1].DefaultContactAccess;
    }

    /**
     * The given Contacts that are volunteers with an Account.
     * @param contactIds the Contacts
     * @return the volunteers with AccountId and PW_Chapter__c
     */
    public static List<Contact> volunteers(Set<Id> contactIds) {
        return [
            SELECT Id, AccountId, PW_Chapter__c
            FROM Contact
            WHERE Id IN :contactIds AND PW_Volunteer_Status__c != NULL AND AccountId != NULL
            WITH SYSTEM_MODE
        ];
    }

    /**
     * The Accounts of the given volunteers.
     * @param contactIds the Contacts
     * @return their Account Ids
     */
    public static Set<Id> accountsOf(Set<Id> contactIds) {
        Set<Id> accountIds = new Set<Id>();
        for (Contact person : volunteers(contactIds)) {
            accountIds.add(person.AccountId);
        }
        return accountIds;
    }

    /**
     * Every volunteer on the given Accounts, with the standard fields so IsPersonAccount is read
     * where the org has Person Accounts and never named where it does not.
     * @param accountIds the Accounts
     * @return the volunteers
     */
    public static List<Contact> volunteersOn(Set<Id> accountIds) {
        return [
            SELECT FIELDS(STANDARD), PW_Chapter__c, PW_Manages_Household__c
            FROM Contact
            WHERE AccountId IN :accountIds AND PW_Volunteer_Status__c != NULL
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Manual Contact shares with Portwood's groups, read as text because ContactShare's fields are not
     * typed in an org whose Contact sharing is Controlled by Parent.
     * @param contactIds the Contacts
     * @param groupIds Portwood's groups
     * @return the shares, with ContactId and UserOrGroupId
     */
    public static List<SObject> contactShares(Set<Id> contactIds, Set<Id> groupIds) {
        return Database.queryWithBinds(
            'SELECT Id, ContactId, UserOrGroupId FROM ContactShare ' +
            'WHERE ContactId IN :contactIds AND RowCause = \'Manual\' AND UserOrGroupId IN :groupIds',
            new Map<String, Object>{ 'contactIds' => contactIds, 'groupIds' => groupIds },
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Manual Account shares with Portwood's groups.
     * @param accountIds the Accounts
     * @param groupIds Portwood's groups
     * @return the shares
     */
    public static List<AccountShare> accountShares(Set<Id> accountIds, Set<Id> groupIds) {
        return [
            SELECT Id, AccountId, UserOrGroupId, AccountAccessLevel
            FROM AccountShare
            WHERE AccountId IN :accountIds AND RowCause = 'Manual' AND UserOrGroupId IN :groupIds
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Reads chapter-shared records with Portwood's shares on them.
     * @param recordType the object, one of the five chapter-shared objects with an Apex sharing reason
     * @param recordIds the record Ids
     * @return the records with PW_Chapter__c and their Portwood shares (both reasons)
     */
    public static List<SObject> recordsWithShares(Schema.SObjectType recordType, Set<Id> recordIds) {
        switch on recordType.getDescribe(SObjectDescribeOptions.DEFERRED).getName() {
            when 'PW_Program__c' {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId, RowCause FROM Shares WHERE RowCause IN :REASONS)
                    FROM PW_Program__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Time_Entry__c' {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId, RowCause FROM Shares WHERE RowCause IN :REASONS)
                    FROM PW_Time_Entry__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Application__c' {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId, RowCause FROM Shares WHERE RowCause IN :REASONS)
                    FROM PW_Application__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Placement__c' {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId, RowCause FROM Shares WHERE RowCause IN :REASONS)
                    FROM PW_Placement__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when else {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId, RowCause FROM Shares WHERE RowCause IN :REASONS)
                    FROM PW_Team_Day_Request__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
        }
    }

    /**
     * Makes missing chapter groups and points each chapter at its group. Group inserts may share a
     * transaction with other records; group members may not, so they are written separately.
     * @param newGroups groups to make, in the same order as their chapters
     * @param chapters the chapters whose group Id to set, with Id and PW_Sharing_Group_Id__c
     */
    public static void saveGroups(List<Group> newGroups, List<PW_Chapter__c> chapters) {
        if (!newGroups.isEmpty()) {
            Database.insert(newGroups, AccessLevel.SYSTEM_MODE);
        }
        if (!chapters.isEmpty()) {
            Database.update(chapters, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Removes and adds group members. Runs in a transaction with no other record changes.
     * @param stale members to remove
     * @param added members to add
     */
    public static void replaceMembers(List<GroupMember> stale, List<GroupMember> added) {
        if (!stale.isEmpty()) {
            Database.delete(stale, AccessLevel.SYSTEM_MODE);
        }
        if (!added.isEmpty()) {
            Database.insert(added, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Removes old Portwood shares and writes new ones. A share the org refuses is skipped, not fatal.
     * @param stale shares to remove
     * @param added shares to write
     * @return how many shares were removed or written
     */
    public static Integer replaceShares(List<SObject> stale, List<SObject> added) {
        Integer changed = 0;
        if (!stale.isEmpty()) {
            Database.delete(stale, AccessLevel.SYSTEM_MODE);
            changed += stale.size();
        }
        if (!added.isEmpty()) {
            for (Database.SaveResult result : Database.insert(added, false, AccessLevel.SYSTEM_MODE)) {
                changed += result.isSuccess() ? 1 : 0;
            }
        }
        return changed;
    }
}
