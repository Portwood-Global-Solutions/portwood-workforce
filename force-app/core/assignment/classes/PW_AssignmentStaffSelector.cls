/**
 * Every query the staff part of the Assignment service runs. Each one runs in user mode with bind
 * variables, so object, field, and sharing access are enforced for the signed-in staff user. The
 * field lists are constants written here, never built from input.
 */
public inherited sharing class PW_AssignmentStaffSelector {
    private static final String SHIFT_FIELDS =
        'Id, Name, PW_Start__c, PW_End__c, PW_Capacity__c, PW_Filled__c, PW_Open_Ended__c, PW_Status__c, ' +
        'PW_Role__r.Name, PW_Role__r.PW_Worker_Type__c, PW_Location__r.Name, PW_Location__r.PW_Time_Zone__c, ' +
        'PW_Role__r.PW_Location__r.Name, PW_Role__r.PW_Location__r.PW_Time_Zone__c';
    private static final String VIEW_FIELDS =
        'Id, PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Worker_Type__c, PW_Hours__c, PW_Check_In_Time__c, ' +
        'PW_Check_Out_Time__c, PW_First_Shift__c, PW_Held_For_Name__c, PW_Waitlist_Position__c, ' +
        'PW_Contact__r.Name, PW_Contact__r.PW_Shifts_Completed__c, PW_Shift__r.Name, ' +
        'PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c, PW_Shift__r.PW_Role__r.Name, PW_Shift__r.PW_Location__r.Name, ' +
        'PW_Shift__r.PW_Location__r.PW_Time_Zone__c, PW_Shift__r.PW_Role__r.PW_Location__r.Name, ' +
        'PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c';
    private static final String NOT_CANCELLED = 'PW_Status__c != \'Cancelled\'';
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads shifts with their role and place.
     * @param shiftIds the shift Ids
     * @return the shifts the user can see
     */
    public List<PW_Shift__c> shiftsById(Set<Id> shiftIds) {
        return (List<PW_Shift__c>) Database.queryWithBinds(
            'SELECT ' + SHIFT_FIELDS + ' FROM PW_Shift__c WHERE Id IN :shiftIds',
            new Map<String, Object>{ 'shiftIds' => shiftIds },
            AccessLevel.USER_MODE
        );
    }

    /**
     * Reads people by Id.
     * @param contactIds the Contact Ids
     * @return the Contacts the user can see
     */
    public List<Contact> contactsById(Set<Id> contactIds) {
        return [SELECT Id, Name FROM Contact WHERE Id IN :contactIds WITH USER_MODE];
    }

    /**
     * Reads the bookings on one shift that matter to a new booking: these people's bookings that are
     * not cancelled, and everyone in line.
     * @param shiftId the shift
     * @param contactIds the people being booked
     * @return the bookings
     */
    public List<PW_Assignment__c> openOnShift(Id shiftId, Set<Id> contactIds) {
        return [
            SELECT Id, PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Waitlist_Position__c
            FROM PW_Assignment__c
            WHERE
                PW_Shift__c = :shiftId
                AND PW_Status__c != 'Cancelled'
                AND (PW_Contact__c IN :contactIds
                OR PW_Status__c = 'Waitlisted')
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads bookings by Id, with what a roster line or an email needs.
     * @param assignmentIds the booking Ids
     * @return the bookings the user can see
     */
    public List<PW_Assignment__c> assignmentsById(Set<Id> assignmentIds) {
        return view('Id IN :ids', new Map<String, Object>{ 'ids' => assignmentIds });
    }

    /**
     * Reads everyone on one shift, cancelled bookings included.
     * @param shiftId the shift
     * @return the roster, by status and then name
     */
    public List<PW_Assignment__c> rosterFor(Id shiftId) {
        return view('PW_Shift__c = :shiftId', new Map<String, Object>{ 'shiftId' => shiftId });
    }

    /**
     * Reads one person's bookings on shifts that start in a time span.
     * @param contactId the person
     * @param fromTime the start of the span, included
     * @param toTime the end of the span, excluded
     * @return the bookings, cancelled ones left out
     */
    public List<PW_Assignment__c> scheduleFor(Id contactId, Datetime fromTime, Datetime toTime) {
        return view(
            'PW_Contact__c = :contactId AND PW_Shift__r.PW_Start__c >= :fromTime AND PW_Shift__r.PW_Start__c < :toTime AND ' +
            NOT_CANCELLED,
            new Map<String, Object>{ 'contactId' => contactId, 'fromTime' => fromTime, 'toTime' => toTime }
        );
    }

    private static List<PW_Assignment__c> view(String condition, Map<String, Object> binds) {
        return (List<PW_Assignment__c>) Database.queryWithBinds(
            'SELECT ' +
                VIEW_FIELDS +
                ' FROM PW_Assignment__c WHERE ' +
                condition +
                ' ORDER BY PW_Shift__r.PW_Start__c ASC, PW_Status__c ASC, PW_Contact__r.Name ASC, Id ASC LIMIT ' +
                MAX_ROWS,
            binds,
            AccessLevel.USER_MODE
        );
    }
}
