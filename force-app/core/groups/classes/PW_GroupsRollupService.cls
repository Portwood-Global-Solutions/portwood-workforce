/**
 * The Rollup part of the Groups service (score/contracts/groups.yaml, A35): each group's Hours This
 * Year is the sum of its current members' Hours This Year, so the group list reads one field instead
 * of every member.
 *
 * Callers are system only: PW_GroupHoursRollupJob runs it nightly at 02:00, after the Contact hours
 * roll-up at 01:00. The reads and the write go through PW_GroupsRollupSystem, because the field is
 * system-managed.
 */
public with sharing class PW_GroupsRollupService implements PW_IGroupsRollupService {
    /** The most groups one call adds up. */
    public static final Integer MAX_GROUPS_PER_CALL = 200;
    /** The label key for a call with too many groups. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    /**
     * Sets each group's Hours This Year to its current members' Hours This Year added up (blank
     * counts as 0), and saves only the groups whose total changed.
     * @param groupIds the groups, at most 200
     * @return how many groups changed
     */
    public Integer recalculateGroupHours(List<Id> groupIds) {
        if (groupIds == null || groupIds.isEmpty()) {
            return 0;
        }
        if (groupIds.size() > MAX_GROUPS_PER_CALL) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'recalculateGroupHours takes at most 200 groups');
        }
        Set<Id> ids = new Set<Id>(groupIds);
        PW_GroupsRollupSelector selector = PW_GroupsRollupSystem.selector();
        Map<Id, Decimal> totals = selector.memberHoursByGroup(ids);
        List<PW_Volunteer_Group__c> changed = new List<PW_Volunteer_Group__c>();
        for (PW_Volunteer_Group__c record : selector.groupsById(ids)) {
            Decimal total = totals.containsKey(record.Id) ? totals.get(record.Id) : 0;
            if (record.PW_Hours_This_Year__c != total) {
                changed.add(new PW_Volunteer_Group__c(Id = record.Id, PW_Hours_This_Year__c = total));
            }
        }
        PW_GroupsRollupSystem.saveHours(changed);
        return changed.size();
    }
}
