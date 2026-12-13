/**
 * Works out which chapter shares to write and which to remove. A record whose Chapter field names a
 * chapter with a group gets one Edit share with that group; every other Portwood share on it is
 * removed. Programs, Time Entries, Applications, Placements, and Team Day Requests get Apex shares
 * with reason PW_Chapter_Member__c; volunteer Contacts get a Manual ContactShare.
 */
public inherited sharing class PW_ChaptersSharingPlan {
    private static final String EDIT = 'Edit';
    private static final Map<Schema.SObjectType, Schema.SObjectType> SHARE_TYPES = new Map<Schema.SObjectType, Schema.SObjectType>{
        Contact.SObjectType => ContactShare.SObjectType,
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

    /**
     * Starts a plan.
     * @param groupByChapter each chapter's group
     */
    public PW_ChaptersSharingPlan(Map<Id, Id> groupByChapter) {
        this.groupByChapter = groupByChapter;
    }

    /**
     * Sorts record Ids by object, refusing any that cannot belong to a chapter.
     * @param recordIds the record Ids
     * @return the Ids by object
     */
    public static Map<Schema.SObjectType, Set<Id>> byType(Set<Id> recordIds) {
        Map<Schema.SObjectType, Set<Id>> sorted = new Map<Schema.SObjectType, Set<Id>>();
        for (Id recordId : recordIds) {
            Schema.SObjectType recordType = recordId?.getSObjectType();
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
            Id target = groupByChapter.get((Id) record.get('PW_Chapter__c'));
            Boolean shared = false;
            for (
                SObject share : record.getSObjects('Shares') == null
                    ? new List<SObject>()
                    : record.getSObjects('Shares')
            ) {
                if (share.get('UserOrGroupId') == target) {
                    shared = true;
                } else {
                    stale.add(share);
                }
            }
            if (target != null && !shared) {
                added.add(newShare(record, target));
            }
        }
    }

    private static SObject newShare(SObject record, Id groupId) {
        if (record instanceof Contact) {
            return new ContactShare(
                ContactId = record.Id,
                UserOrGroupId = groupId,
                ContactAccessLevel = EDIT,
                RowCause = 'Manual'
            );
        }
        SObject share = SHARE_TYPES.get(record.getSObjectType()).newSObject();
        share.put('ParentId', record.Id);
        share.put('UserOrGroupId', groupId);
        share.put('AccessLevel', EDIT);
        share.put('RowCause', PW_ChaptersSharingSystem.REASON);
        return share;
    }
}
