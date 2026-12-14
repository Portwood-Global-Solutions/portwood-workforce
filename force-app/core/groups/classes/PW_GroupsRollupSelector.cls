/**
 * Reads for the Rollup part of the Groups service (GRP-012): each group's saved Hours This Year, and
 * its current members' Hours This Year added up in one aggregate query. The queries are fixed text
 * with binds for every value; only the access level changes. PW_GroupsRollupSystem builds one in
 * system mode for the nightly roll-up.
 */
public inherited sharing class PW_GroupsRollupSelector {
    private static final String GROUPS_QUERY = 'SELECT Id, PW_Hours_This_Year__c FROM PW_Volunteer_Group__c WHERE Id IN :groupIds';
    private static final String MEMBER_HOURS_QUERY =
        'SELECT PW_Volunteer_Group__c groupId, SUM(PW_Contact__r.PW_Hours_This_Year__c) total ' +
        'FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c IN :groupIds GROUP BY PW_Volunteer_Group__c';

    private final AccessLevel access;

    /**
     * Builds a selector that reads in the given mode.
     * @param access USER_MODE, or SYSTEM_MODE for the roll-up's own reads
     */
    public PW_GroupsRollupSelector(AccessLevel access) {
        this.access = access;
    }

    /**
     * The groups with the Hours This Year they hold now.
     * @param groupIds the groups
     * @return the groups that exist
     */
    public List<PW_Volunteer_Group__c> groupsById(Set<Id> groupIds) {
        return Database.queryWithBinds(GROUPS_QUERY, new Map<String, Object>{ 'groupIds' => groupIds }, access);
    }

    /**
     * Adds up the current members' Hours This Year, one total per group that has members. A group with
     * no members is left out; a member with blank hours adds nothing.
     * @param groupIds the groups
     * @return each group's total, by group Id
     */
    public Map<Id, Decimal> memberHoursByGroup(Set<Id> groupIds) {
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        List<AggregateResult> rows = Database.queryWithBinds(
            MEMBER_HOURS_QUERY,
            new Map<String, Object>{ 'groupIds' => groupIds },
            access
        );
        for (AggregateResult row : rows) {
            Decimal total = (Decimal) row.get('total');
            totals.put((Id) row.get('groupId'), total == null ? 0 : total);
        }
        return totals;
    }
}
