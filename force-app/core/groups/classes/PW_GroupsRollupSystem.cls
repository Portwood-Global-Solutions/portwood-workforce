/**
 * Record access for the nightly group hours roll-up (GRP-012): reads every group's members and saves
 * each group's Hours This Year.
 *
 * Why system mode and without sharing: Hours This Year on a Volunteer Group is a system-managed
 * field. No permission set may edit it, and the total must count every current member whatever the
 * user who scheduled the job can see. Only PW_GroupsRollupService calls this class, for callers of
 * type system (PW_GroupHoursRollupJob); it writes only that one field and returns nothing to a client.
 */
public without sharing class PW_GroupsRollupSystem {
    /**
     * A selector that reads in system mode.
     * @return the selector
     */
    public static PW_GroupsRollupSelector selector() {
        return new PW_GroupsRollupSelector(AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves the groups' new Hours This Year.
     * @param changed groups holding only an Id and a new Hours This Year
     */
    public static void saveHours(List<PW_Volunteer_Group__c> changed) {
        if (!changed.isEmpty()) {
            Database.update(changed, AccessLevel.SYSTEM_MODE);
        }
    }
}
