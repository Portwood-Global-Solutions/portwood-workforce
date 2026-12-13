/**
 * Works out which chapter and all-staff shares to write and which to remove. While Chapters is on, a
 * record whose Chapter field names a chapter gets one Edit share with that chapter's group (none until
 * the chapter has a group); a record with no chapter, and every record while Chapters is off, gets one
 * Edit share with PW_All_Staff (reason PW_All_Staff__c). Every other Portwood share on it is removed. Programs, Time Entries, Applications, Placements, and Team Day Requests get Apex shares
 * with reason PW_Chapter_Member__c. Volunteer Contacts are accepted but left to CHP-008, which shares
 * them through their Contact or Account depending on the org's Contact sharing.
 */
public inherited sharing class PW_ChaptersSharingPlan {
    private static final String EDIT = 'Edit';
    private static final Map<Schema.SObjectType, Schema.SObjectType> SHARE_TYPES = new Map<Schema.SObjectType, Schema.SObjectType>{
        PW_Program__c.SObjectType => PW_Program__Share.SObjectType,
        PW_Time_Entry__c.SObjectType => PW_Time_Entry__Share.SObjectType,
        PW_Application__c.SObjectType => PW_Application__Share.SObjectType,
        PW_Placement__c.SObjectType => PW_Placement__Share.SObjectType,
        PW_Team_Day_Request__c.SObjectType => PW_Team_Day_Request__Share.SObjectType
    };

    /** Shares to remove. */
    public final List<SObject> stale = new List<SObject>();
    /** Shares to write. */
    public final List<SObject> added = new List<SObject>();
    private final Map<Id, Id> groupByChapter;
    private final Id allStaffId;

    /**
     * Starts a plan.
     * @param groupByChapter each chapter's group, or null while Chapters is off
     * @param allStaffId the PW_All_Staff group, or null if the org lacks it
     */
    public PW_ChaptersSharingPlan(Map<Id, Id> groupByChapter, Id allStaffId) {
        this.groupByChapter = groupByChapter;
        this.allStaffId = allStaffId;
    }

    /**
     * Sorts record Ids by object, refusing any that cannot belong to a chapter. Contacts are skipped
     * (CHP-008 shares volunteers).
     * @param recordIds the record Ids
     * @return the Ids by object
     */
    public static Map<Schema.SObjectType, Set<Id>> byType(Set<Id> recordIds) {
        Map<Schema.SObjectType, Set<Id>> sorted = new Map<Schema.SObjectType, Set<Id>>();
        for (Id recordId : recordIds) {
            Schema.SObjectType recordType = recordId?.getSObjectType();
            if (recordType == Contact.SObjectType) {
                continue;
            }
            if (!SHARE_TYPES.containsKey(recordType)) {
                throw new PW_Exception('Only chapter records can be shared').withLabelKey('PW_Error_Chp_Wrong_Object');
            }
            if (!sorted.containsKey(recordType)) {
                sorted.put(recordType, new Set<Id>());
            }
            sorted.get(recordType).add(recordId);
        }
        return sorted;
    }

    /**
     * Plans the shares of some records.
     * @param records records with PW_Chapter__c and their Portwood shares as Shares
     */
    public void plan(List<SObject> records) {
        for (SObject record : records) {
            Id chapterId = groupByChapter == null ? null : (Id) record.get('PW_Chapter__c');
            if (chapterId == null) {
                planOne(record, allStaffId, PW_ChaptersSharingSystem.ALL_STAFF);
            } else {
                planOne(record, groupByChapter.get(chapterId), PW_ChaptersSharingSystem.REASON);
            }
        }
    }

    private void planOne(SObject record, Id target, String reason) {
        Boolean shared = false;
        for (SObject share : sharesOf(record)) {
            if (share.get('UserOrGroupId') == target && share.get('RowCause') == reason) {
                shared = true;
            } else {
                stale.add(share);
            }
        }
        if (target != null && !shared) {
            added.add(newShare(record, target, reason));
        }
    }

    private static List<SObject> sharesOf(SObject record) {
        List<SObject> shares = record.getSObjects('Shares');
        return shares == null ? new List<SObject>() : shares;
    }

    private static SObject newShare(SObject record, Id groupId, String reason) {
        SObject share = SHARE_TYPES.get(record.getSObjectType()).newSObject();
        share.put('ParentId', record.Id);
        share.put('UserOrGroupId', groupId);
        share.put('AccessLevel', EDIT);
        share.put('RowCause', reason);
        return share;
    }
}
