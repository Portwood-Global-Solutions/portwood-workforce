/**
 * Reads for the Roster part of the Hours service, in user mode: assignments with their shift's
 * day and time zone, a shift with its roster, people a walk-in may already be, and current waiver
 * signatures. Reads for shift leads and the portal go through `PW_HoursRosterSystem` instead.
 */
public inherited sharing class PW_HoursRosterSelector extends PW_Selector {
    private static final String WAIVER_VALID = 'Valid';
    private static final Integer MATCH_ROWS = 1;

    /**
     * The Assignment object.
     * @return PW_Assignment__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Assignment__c.SObjectType;
    }

    /**
     * Fields a roster row needs.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            PW_Assignment__c.PW_Shift__c,
            PW_Assignment__c.PW_Contact__c,
            PW_Assignment__c.PW_Status__c,
            PW_Assignment__c.PW_Check_In_Time__c,
            PW_Assignment__c.PW_Check_Out_Time__c,
            PW_Assignment__c.PW_Hours__c
        };
    }

    /**
     * Assignments with their shift's times, time zone, and who approves its hours, for roster
     * actions. One query.
     * @param assignmentIds the Assignments
     * @return the Assignments the running user can see, by Id
     */
    public Map<Id, PW_Assignment__c> selectForRoster(Set<Id> assignmentIds) {
        return new Map<Id, PW_Assignment__c>(
            [
                SELECT
                    Id,
                    PW_Shift__c,
                    PW_Contact__c,
                    PW_Status__c,
                    PW_Check_In_Time__c,
                    PW_Check_Out_Time__c,
                    PW_Hours__c,
                    PW_Hours_Status__c,
                    PW_Left_Early__c,
                    PW_Shift__r.PW_Start__c,
                    PW_Shift__r.PW_End__c,
                    PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                    PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c,
                    PW_Shift__r.PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c
                FROM PW_Assignment__c
                WHERE Id IN :assignmentIds
                WITH USER_MODE
            ]
        );
    }

    /**
     * A shift with its time zone, who approves its hours, and its whole roster. One query.
     * @param shiftId the Shift
     * @return the Shift with its Assignments, or null when the running user cannot see it
     */
    public PW_Shift__c selectShiftWithRoster(Id shiftId) {
        List<PW_Shift__c> shifts = [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_End__c,
                PW_Status__c,
                PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c,
                (
                    SELECT
                        Id,
                        PW_Shift__c,
                        PW_Contact__c,
                        PW_Status__c,
                        PW_Check_In_Time__c,
                        PW_Check_Out_Time__c,
                        PW_Hours__c,
                        PW_Hours_Status__c,
                        PW_Left_Early__c
                    FROM PW_Assignments__r
                    ORDER BY Id
                )
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH USER_MODE
        ];
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * A shift with its times and time zone, for a walk-in.
     * @param shiftId the Shift
     * @return the Shift, or null when the running user cannot see it
     */
    public PW_Shift__c selectShift(Id shiftId) {
        List<PW_Shift__c> shifts = [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_End__c,
                PW_Status__c,
                PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH USER_MODE
        ];
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * The person a walk-in may already be, by email address. The oldest record wins.
     * @param email the email address
     * @return the Contact, or null when there is none
     */
    public Contact selectContactByEmail(String email) {
        List<Contact> people = [
            SELECT Id
            FROM Contact
            WHERE Email = :email
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT :MATCH_ROWS
        ];
        return people.isEmpty() ? null : people[0];
    }

    /**
     * The person a walk-in may already be, by name and phone number. The oldest record wins.
     * @param firstName the first name
     * @param lastName the last name
     * @param phone the phone number, matched against Phone (Mobile is not readable to coordinators)
     * @return the Contact, or null when there is none
     */
    public Contact selectContactByNameAndPhone(String firstName, String lastName, String phone) {
        List<Contact> people = [
            SELECT Id
            FROM Contact
            WHERE FirstName = :firstName AND LastName = :lastName AND Phone = :phone
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT :MATCH_ROWS
        ];
        return people.isEmpty() ? null : people[0];
    }

    /**
     * A person's assignments on one shift.
     * @param shiftId the Shift
     * @param contactId the Contact
     * @return the Assignments, oldest first
     */
    public List<PW_Assignment__c> selectOnShiftFor(Id shiftId, Id contactId) {
        return (List<PW_Assignment__c>) queryWhere(
            'PW_Shift__c = :shiftId AND PW_Contact__c = :contactId',
            new Map<String, Object>{ 'shiftId' => shiftId, 'contactId' => contactId }
        );
    }

    /**
     * Whether a person has a waiver signature that still counts today.
     * @param contactId the Contact
     * @return true when a Valid signature has not expired
     */
    public Boolean hasCurrentWaiver(Id contactId) {
        Date today = Date.today();
        return [
                SELECT COUNT()
                FROM PW_Waiver_Acceptance__c
                WHERE
                    PW_Contact__c = :contactId
                    AND PW_Status__c = :WAIVER_VALID
                    AND (PW_Expires_On__c = NULL
                    OR PW_Expires_On__c >= :today)
                WITH USER_MODE
            ] > 0;
    }
}
