/**
 * The Directory part of the Groups service: staff list groups and open one with its members
 * (score/contracts/groups.yaml, A22).
 *
 * Both operations read in user mode through PW_GroupsDirectorySelector, so a group the user cannot
 * see is never listed and opens as PW_Error_Not_Found. Member counts come from the Member Count
 * roll-up, and hours from the group's Hours This Year, which PW_GroupHoursRollupJob fills nightly.
 * A user with no read access to groups at all is refused with PW_Error_Not_Authorized.
 */
public with sharing class PW_GroupsDirectoryService implements PW_IGroupsDirectoryService {
    private static final String SORT_BY_NAME = 'Name';
    private static final String SORT_BY_NEWEST = 'Newest';
    private static final String SORT_BY_LARGEST = 'Largest';
    private static final Set<String> ALL_SORT_ORDERS = new Set<String>{ SORT_BY_NAME, SORT_BY_NEWEST, SORT_BY_LARGEST };

    private final PW_GroupsDirectorySelector selector = new PW_GroupsDirectorySelector();

    /**
     * Lists active groups, at most 2000, in the asked order, continuing after an earlier answer's
     * last group.
     * @param sortBy Name, Newest, or Largest
     * @param afterGroupId the last groupId of an earlier answer, or null for the first page
     * @return one entry per group
     */
    public List<PW_GroupViewDto> listGroups(String sortBy, Id afterGroupId) {
        if (sortBy == null || !ALL_SORT_ORDERS.contains(sortBy)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'sortBy must be Name, Newest, or Largest');
        }
        List<PW_Volunteer_Group__c> page;
        try {
            page = pageOf(sortBy, anchorFor(afterGroupId));
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized('The user cannot read groups: ' + error.getMessage());
        }
        List<PW_GroupViewDto> answer = new List<PW_GroupViewDto>();
        for (PW_Volunteer_Group__c record : page) {
            answer.add(groupView(record));
        }
        return answer;
    }

    /**
     * Opens one group with its members and whether each one's waiver is current.
     * @param groupId the group
     * @return the group and its members
     */
    public PW_GroupDetailDto getGroup(Id groupId) {
        PW_Volunteer_Group__c record;
        try {
            record = groupId == null ? null : selector.groupWithMembers(groupId);
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized('The user cannot read groups: ' + error.getMessage());
        }
        if (record == null) {
            throw new PW_Exception('The group is gone or hidden from the user')
                .withLabelKey(PW_RestSupport.LABEL_NOT_FOUND);
        }
        List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();
        for (PW_Group_Member__c member : record.PW_Members__r) {
            members.add(member);
        }
        Set<Id> withWaiver = selector.contactsWithCurrentWaiver(PW_GroupsGroupsViews.contactIdsOf(members));
        PW_GroupDetailDto answer = new PW_GroupDetailDto();
        answer.details = groupView(record);
        answer.members = new List<PW_GroupMemberViewDto>();
        for (PW_Group_Member__c member : members) {
            answer.members.add(PW_GroupsGroupsViews.memberView(member, withWaiver));
        }
        return answer;
    }

    // The group a page continues after, or null for the first page.
    private PW_Volunteer_Group__c anchorFor(Id afterGroupId) {
        if (afterGroupId == null) {
            return null;
        }
        PW_Volunteer_Group__c anchor = afterGroupId.getSobjectType() == PW_Volunteer_Group__c.SObjectType
            ? selector.anchorOf(afterGroupId)
            : null;
        if (anchor == null) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'afterGroupId is not a group the user can see'
            );
        }
        return anchor;
    }

    private List<PW_Volunteer_Group__c> pageOf(String sortBy, PW_Volunteer_Group__c anchor) {
        if (sortBy == SORT_BY_NEWEST) {
            return selector.byNewest(anchor);
        }
        if (sortBy == SORT_BY_LARGEST) {
            return selector.byLargest(anchor);
        }
        return selector.byName(anchor);
    }

    // A group at a glance: the roll-ups' member count and Hours This Year (A35: the nightly
    // PW_GroupHoursRollupJob fills it, so no member hours are read here).
    private static PW_GroupViewDto groupView(PW_Volunteer_Group__c record) {
        PW_GroupViewDto view = new PW_GroupViewDto();
        view.groupId = record.Id;
        view.name = record.Name;
        view.kind = record.PW_Group_Type__c;
        view.leaderName = record.PW_Leader__r?.Name;
        view.accountId = record.PW_Account__c;
        view.memberCount = record.PW_Member_Count__c == null ? 0 : record.PW_Member_Count__c.intValue();
        view.hoursThisYear = record.PW_Hours_This_Year__c == null ? 0 : record.PW_Hours_This_Year__c;
        return view;
    }
}
