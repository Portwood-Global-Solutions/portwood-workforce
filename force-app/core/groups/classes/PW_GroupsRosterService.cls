/**
 * The Roster part of the Groups service: staff take members out of a group from its record (A36,
 * score/contracts/groups.yaml).
 *
 * Runs in user mode: it reads through PW_GroupsRosterSelector and deletes and updates with
 * AccessLevel.USER_MODE, so a user who cannot see or delete a member takes no one out. Each member
 * gets its own result and the call never fails as a whole for one of them. The Contacts stay.
 */
public with sharing class PW_GroupsRosterService implements PW_IGroupsRosterService {
    /** Label key for more than MAX_MEMBER_IDS Ids. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a member that is gone or that the user cannot see. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for taking out the last adult of a group that still has a minor. */
    public static final String LABEL_NEEDS_GUARDIAN = 'PW_Error_Grp_Minor_Needs_Guardian';

    private static final Integer MAX_MEMBER_IDS = 200;

    private final PW_GroupsRosterSelector selector = new PW_GroupsRosterSelector();

    /**
     * Takes members out of their groups. Taking out a group's Leader clears the group's Leader.
     * Taking out the last adult of a group that still has a minor is refused for that member.
     * @param memberIds the Group Members to take out, at most 200
     * @return one result per Id, in the order given
     */
    public List<PW_RecordResultDto> removeMembers(List<Id> memberIds) {
        List<Id> asked = memberIds == null ? new List<Id>() : memberIds;
        if (asked.size() > MAX_MEMBER_IDS) {
            throw new PW_Exception('removeMembers takes at most ' + MAX_MEMBER_IDS + ' Ids')
                .withLabelKey(LABEL_TOO_MANY);
        }
        Map<Id, String> refusals = new Map<Id, String>();
        PW_GroupsRosterPlan plan = new PW_GroupsRosterPlan(new Set<Id>(asked));
        if (!asked.isEmpty() && Schema.SObjectType.PW_Group_Member__c.isAccessible()) {
            plan.decide(visibleGroups(new Set<Id>(asked)));
            refusals.putAll(plan.refusals);
            refusals.putAll(deleteMembers(plan.leaving));
            clearLeaders(plan, refusals.keySet());
        }
        return resultsFor(asked, plan.found, refusals);
    }

    // A user who cannot read a group or member field sees no one, so every Id answers Not Found.
    private List<PW_Volunteer_Group__c> visibleGroups(Set<Id> memberIds) {
        try {
            return selector.groupsHoldingMembers(memberIds);
        } catch (QueryException error) {
            return new List<PW_Volunteer_Group__c>();
        }
    }

    private static Map<Id, String> deleteMembers(List<PW_Group_Member__c> leaving) {
        Map<Id, String> failures = new Map<Id, String>();
        if (leaving.isEmpty()) {
            return failures;
        }
        List<Database.DeleteResult> results = Database.delete(leaving, false, AccessLevel.USER_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                failures.put(leaving[i].Id, PW_Exception.LABEL_VALIDATION);
            }
        }
        return failures;
    }

    private static void clearLeaders(PW_GroupsRosterPlan plan, Set<Id> keptIds) {
        List<PW_Volunteer_Group__c> cleared = new List<PW_Volunteer_Group__c>();
        for (Id memberId : plan.leaderMembers.keySet()) {
            if (!keptIds.contains(memberId)) {
                cleared.add(new PW_Volunteer_Group__c(Id = plan.leaderMembers.get(memberId), PW_Leader__c = null));
            }
        }
        if (!cleared.isEmpty()) {
            Database.update(cleared, false, AccessLevel.USER_MODE);
        }
    }

    private static List<PW_RecordResultDto> resultsFor(List<Id> asked, Set<Id> found, Map<Id, String> refusals) {
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id memberId : asked) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = memberId;
            result.errorKey = found.contains(memberId) ? refusals.get(memberId) : LABEL_NOT_FOUND;
            result.success = result.errorKey == null;
            results.add(result);
        }
        return results;
    }
}
