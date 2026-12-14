/**
 * Staff reads for the waitlist, in user mode: a user sees only the shifts and Assignments their
 * permission sets and sharing allow. Portal and system reads go through `PW_WaitlistCoreSystem`.
 */
public inherited sharing class PW_WaitlistCoreSelector {
    /**
     * Shifts by Id, with what a promotion needs to know about spots.
     * @param shiftIds the shifts
     * @return the shifts the running user can see; none when the user cannot read shifts at all
     */
    public List<PW_Shift__c> selectShifts(Set<Id> shiftIds) {
        if (!PW_Shift__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
            return new List<PW_Shift__c>();
        }
        return [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_End__c,
                PW_Status__c,
                PW_Open_Ended__c,
                PW_Open_Spots__c,
                PW_Location__r.Name
            FROM PW_Shift__c
            WHERE Id IN :shiftIds
            WITH USER_MODE
        ];
    }

    /**
     * The people in line for some shifts, in line order: Waitlist Position, then the time they asked.
     * @param shiftIds the shifts
     * @return the waitlisted Assignments the running user can see
     */
    public List<PW_Assignment__c> selectLines(Set<Id> shiftIds) {
        return [
            SELECT
                Id,
                PW_Shift__c,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Status__c,
                PW_Waitlist_Position__c,
                CreatedDate
            FROM PW_Assignment__c
            WHERE PW_Shift__c IN :shiftIds AND PW_Status__c = :PW_WaitlistCoreService.WAITLISTED
            WITH USER_MODE
            ORDER BY PW_Shift__c, PW_Waitlist_Position__c ASC NULLS LAST, CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Assignments by Id, whatever their status.
     * @param assignmentIds the Assignments
     * @return the Assignments the running user can see
     */
    public List<PW_Assignment__c> selectAssignments(Set<Id> assignmentIds) {
        return [
            SELECT Id, PW_Shift__c, PW_Contact__c, PW_Status__c
            FROM PW_Assignment__c
            WHERE Id IN :assignmentIds
            WITH USER_MODE
        ];
    }
}
