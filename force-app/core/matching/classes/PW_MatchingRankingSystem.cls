/**
 * The Ranking reads in system mode, for scoreForShift and scoreForShifts only.
 *
 * Why system mode and without sharing: scoreForShift and scoreForShifts have system callers only (contract callers:
 * [system], exposure internal). Coverage waves and the nightly auto-fill run as whoever scheduled
 * them, and a shift lead's cover request runs as the portal guest user, which holds no object
 * permissions and no sharing by design (guest-safe endpoint standards). Each caller has already
 * checked the shift: staff in user mode, a lead by leading it. Nothing here goes back to a client:
 * the caller gets scores and uses them to choose whom to email.
 */
public without sharing class PW_MatchingRankingSystem extends PW_MatchingRankingSelector {
    /**
     * How the reads run: system mode.
     * @return AccessLevel.SYSTEM_MODE
     */
    protected override AccessLevel mode() {
        return AccessLevel.SYSTEM_MODE;
    }

    // Apex applies the sharing of the class whose code runs, so each read is called from here to run
    // without sharing; the selector's own code is inherited sharing.

    /**
     * A shift, in system mode and without sharing.
     * @param shiftId the shift
     * @return the shift, or null when it does not exist
     */
    public override PW_Shift__c selectShift(Id shiftId) {
        return super.selectShift(shiftId);
    }

    /**
     * A role's wanted skills, in system mode and without sharing.
     * @param roleId the role
     * @return its role skills
     */
    public override List<PW_Role_Skill__c> selectRoleSkills(Id roleId) {
        return super.selectRoleSkills(roleId);
    }

    /**
     * Shifts, in system mode and without sharing (scoreForShifts).
     * @param shiftIds the shifts
     * @return the shifts that exist
     */
    public override List<PW_Shift__c> selectShifts(Set<Id> shiftIds) {
        return super.selectShifts(shiftIds);
    }

    /**
     * Several roles' wanted skills, in system mode and without sharing.
     * @param roleIds the roles
     * @return their role skills
     */
    public override List<PW_Role_Skill__c> selectRoleSkills(Set<Id> roleIds) {
        return super.selectRoleSkills(roleIds);
    }

    /**
     * People with their wanted skills and availability, in system mode and without sharing.
     * @param contactIds the people
     * @param skillIds the skills the roles want
     * @param days the shifts' days of the week
     * @return the people, by name
     */
    public override List<Contact> selectPeople(Set<Id> contactIds, Set<Id> skillIds, Set<String> days) {
        return super.selectPeople(contactIds, skillIds, days);
    }

    /**
     * The people's bookings around the shifts, in system mode and without sharing.
     * @param contactIds the people
     * @param shifts the shifts
     * @return the bookings, with their shift's times
     */
    public override List<PW_Assignment__c> selectBookings(Set<Id> contactIds, List<PW_Shift__c> shifts) {
        return super.selectBookings(contactIds, shifts);
    }

    /**
     * People whose time is taken during a shift, in system mode and without sharing.
     * @param contactIds the people to check
     * @param shift the shift
     * @return the busy people's Ids
     */
    public override Set<Id> selectBusy(Set<Id> contactIds, PW_Shift__c shift) {
        return super.selectBusy(contactIds, shift);
    }
}
