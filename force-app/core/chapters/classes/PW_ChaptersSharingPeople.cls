/**
 * Plans the shares that let staff see and change volunteers (A15). Every volunteer Contact (one with a
 * Volunteer Status) is shared Read/Edit with PW_All_Staff and, while Chapters is on, with their
 * chapter's group. How depends on the org's Contact default (Organization.DefaultContactAccess):
 * Private or Public Read Only gives a Manual ContactShare; Controlled by Parent gives a Manual
 * AccountShare on the volunteer's Account, Edit on a household Account (Manages Household) or their own
 * person account and Read on any other, so a company's other Contacts are not opened for editing;
 * Public Read/Write gives nothing. A volunteer with no Account is never shared: Salesforce takes the
 * share and gives no access. Both share kinds are built from the describe, never as typed fields,
 * because typed ContactShare code does not compile in an org whose Contact sharing is Controlled by
 * Parent. Only Manual shares with Portwood's groups are read or removed.
 */
public inherited sharing class PW_ChaptersSharingPeople {
    private static final String EDIT = 'Edit';
    private static final String READ = 'Read';
    private static final String NONE = 'None';
    private static final String MANUAL = 'Manual';
    private static final Map<String, Schema.SObjectType> SHARE_TYPES = new Map<String, Schema.SObjectType>();
    private final Map<Id, Id> targetByChapter;
    private final Id allStaffId;

    /**
     * Starts a plan for volunteers.
     * @param targetByChapter each chapter's group, or null while Chapters is off
     * @param allStaffId the PW_All_Staff group, or null if the org lacks it
     */
    public PW_ChaptersSharingPeople(Map<Id, Id> targetByChapter, Id allStaffId) {
        this.targetByChapter = targetByChapter;
        this.allStaffId = allStaffId;
    }

    /**
     * Adds the volunteers' stale and missing shares to a plan.
     * @param contactIds the Contacts to share
     * @param portwoodGroups every chapter group and the all-staff group
     * @param plan the plan whose stale and added lists to fill
     */
    public void plan(Set<Id> contactIds, Set<Id> portwoodGroups, PW_ChaptersSharingPlan plan) {
        String access = PW_ChaptersSharingSystem.contactDefault();
        if (access == 'ControlledByParent') {
            planAccounts(contactIds, portwoodGroups, plan);
        } else if (access != EDIT) {
            planContacts(contactIds, portwoodGroups, plan);
        }
    }

    private void planContacts(Set<Id> contactIds, Set<Id> portwoodGroups, PW_ChaptersSharingPlan plan) {
        Map<Id, Set<Id>> wanted = new Map<Id, Set<Id>>();
        for (Contact person : PW_ChaptersSharingSystem.volunteers(contactIds)) {
            wanted.put(person.Id, groupsFor(person));
        }
        for (SObject share : PW_ChaptersSharingSystem.contactShares(contactIds, portwoodGroups)) {
            Set<Id> groups = wanted.get((Id) share.get('ContactId'));
            if (groups == null || !groups.remove((Id) share.get('UserOrGroupId'))) {
                plan.stale.add(share);
            }
        }
        for (Id contactId : wanted.keySet()) {
            for (Id groupId : wanted.get(contactId)) {
                plan.added.add(
                    newShare(
                        'ContactShare',
                        new Map<String, Object>{
                            'ContactId' => contactId,
                            'UserOrGroupId' => groupId,
                            'ContactAccessLevel' => EDIT
                        }
                    )
                );
            }
        }
    }

    private void planAccounts(Set<Id> contactIds, Set<Id> portwoodGroups, PW_ChaptersSharingPlan plan) {
        Set<Id> accountIds = PW_ChaptersSharingSystem.accountsOf(contactIds);
        Map<Id, Map<Id, String>> wanted = wantedLevels(accountIds);
        for (AccountShare share : PW_ChaptersSharingSystem.accountShares(accountIds, portwoodGroups)) {
            Map<Id, String> levels = wanted.get(share.AccountId);
            if (levels != null && levels.get(share.UserOrGroupId) == share.AccountAccessLevel) {
                levels.remove(share.UserOrGroupId);
            } else {
                plan.stale.add(share);
            }
        }
        for (Id accountId : wanted.keySet()) {
            Map<Id, String> levels = wanted.get(accountId);
            for (Id groupId : levels.keySet()) {
                plan.added.add(
                    newShare(
                        'AccountShare',
                        new Map<String, Object>{
                            'AccountId' => accountId,
                            'UserOrGroupId' => groupId,
                            'AccountAccessLevel' => levels.get(groupId),
                            'OpportunityAccessLevel' => NONE,
                            'CaseAccessLevel' => NONE
                        }
                    )
                );
            }
        }
    }

    private Map<Id, Map<Id, String>> wantedLevels(Set<Id> accountIds) {
        Map<Id, Map<Id, String>> wanted = new Map<Id, Map<Id, String>>();
        for (Contact person : PW_ChaptersSharingSystem.volunteersOn(accountIds)) {
            if (!wanted.containsKey(person.AccountId)) {
                wanted.put(person.AccountId, new Map<Id, String>());
            }
            Map<Id, String> levels = wanted.get(person.AccountId);
            for (Id groupId : groupsFor(person)) {
                levels.put(groupId, levels.get(groupId) == EDIT || ownsAccount(person) ? EDIT : READ);
            }
        }
        return wanted;
    }

    private Set<Id> groupsFor(Contact person) {
        Set<Id> groups = new Set<Id>();
        if (allStaffId != null) {
            groups.add(allStaffId);
        }
        Id chapterGroup = targetByChapter?.get(person.PW_Chapter__c);
        if (chapterGroup != null) {
            groups.add(chapterGroup);
        }
        return groups;
    }

    private static Boolean ownsAccount(Contact person) {
        return person.PW_Manages_Household__c == true ||
            person.getPopulatedFieldsAsMap().get('IsPersonAccount') == true;
    }

    private static SObject newShare(String objectName, Map<String, Object> values) {
        if (!SHARE_TYPES.containsKey(objectName)) {
            SHARE_TYPES.put(
                objectName,
                Schema.describeSObjects(new List<String>{ objectName }, SObjectDescribeOptions.DEFERRED)[0]
                    .getSObjectType()
            );
        }
        SObject share = SHARE_TYPES.get(objectName).newSObject();
        for (String field : values.keySet()) {
            share.put(field, values.get(field));
        }
        share.put('RowCause', MANUAL);
        return share;
    }
}
