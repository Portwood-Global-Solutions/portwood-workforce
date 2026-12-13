/**
 * Writes chapter sharing: each chapter's public group and its one member, and the shares that give
 * the group the chapter's records.
 *
 * Why system mode and without sharing: a coordinator who moves a record into another chapter cannot,
 * in user mode, share it with that chapter's group or remove the old chapter's share, and no
 * Portwood permission set grants edit on Group, GroupMember, or the share objects. Only
 * PW_ChaptersSharingService and PW_ChapterSharingJob call this class, with Ids they have checked:
 * records whose own Chapter field names the chapter, and groups named after Portwood chapters. It
 * only touches shares with Portwood's row cause (PW_Chapter_Member__c, or Manual ContactShares that
 * point at a chapter group) and groups named PW_Chapter_<chapter Id>.
 */
public without sharing class PW_ChaptersSharingSystem {
    /** The Apex sharing reason on every chapter-shared object. */
    public static final String REASON = 'PW_Chapter_Member__c';
    private static final String MANUAL = 'Manual';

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
     * Reads chapter-shared records with Portwood's shares on them.
     * @param recordType the object, one of the six chapter-shared objects
     * @param recordIds the record Ids
     * @param groupIds every chapter group, to tell Portwood's Manual ContactShares from others
     * @return the records with PW_Chapter__c and their Portwood shares
     */
    public static List<SObject> recordsWithShares(Schema.SObjectType recordType, Set<Id> recordIds, Set<Id> groupIds) {
        switch on recordType.getDescribe(SObjectDescribeOptions.DEFERRED).getName() {
            when 'Contact' {
                return [
                    SELECT
                        Id,
                        PW_Chapter__c,
                        (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :MANUAL AND UserOrGroupId IN :groupIds)
                    FROM Contact
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Program__c' {
                return [
                    SELECT Id, PW_Chapter__c, (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :REASON)
                    FROM PW_Program__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Time_Entry__c' {
                return [
                    SELECT Id, PW_Chapter__c, (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :REASON)
                    FROM PW_Time_Entry__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Application__c' {
                return [
                    SELECT Id, PW_Chapter__c, (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :REASON)
                    FROM PW_Application__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when 'PW_Placement__c' {
                return [
                    SELECT Id, PW_Chapter__c, (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :REASON)
                    FROM PW_Placement__c
                    WHERE Id IN :recordIds
                    WITH SYSTEM_MODE
                ];
            }
            when else {
                return [
                    SELECT Id, PW_Chapter__c, (SELECT Id, UserOrGroupId FROM Shares WHERE RowCause = :REASON)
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
     * Removes old Portwood shares and writes new ones. A share the org refuses (for example a
     * ContactShare where Contact sharing is controlled by the Account) is skipped, not fatal.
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
