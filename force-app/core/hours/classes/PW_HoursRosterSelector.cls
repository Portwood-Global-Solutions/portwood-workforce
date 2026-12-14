/**
 * Reads for the Roster part of the Hours service: assignments with their shift's day, time zone,
 * and lead, a shift with its roster, people a walk-in may already be, and current waiver
 * signatures. Staff reads run in user mode. `PW_HoursRosterSystem` builds one in system mode for
 * shift leads and self check-in, and itself limits every read to the resolved person's shifts.
 * The queries are fixed text with binds for every value; only the access level changes.
 */
public inherited sharing class PW_HoursRosterSelector {
    private static final String WAIVER_VALID = 'Valid';
    private static final Integer MATCH_ROWS = 1;
    private static final String SHIFT_FIELDS =
        'Id, Name, PW_Start__c, PW_End__c, PW_Status__c, PW_Lead_Contact__c, PW_Location__r.PW_Time_Zone__c, ' +
        'PW_Role__r.PW_Location__r.PW_Time_Zone__c, PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c';
    private static final String BOOKING_FIELDS =
        'Id, PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Check_In_Time__c, PW_Check_Out_Time__c, ' +
        'PW_Hours__c, PW_Hours_Status__c, PW_Left_Early__c';
    private static final String FOR_ROSTER =
        'SELECT ' +
        BOOKING_FIELDS +
        ', PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c, PW_Shift__r.PW_Lead_Contact__c, ' +
        'PW_Shift__r.PW_Location__r.PW_Time_Zone__c, PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c, ' +
        'PW_Shift__r.PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c ' +
        'FROM PW_Assignment__c WHERE Id IN :ids';
    private static final String SHIFT_WITH_ROSTER =
        'SELECT ' +
        SHIFT_FIELDS +
        ', (SELECT ' +
        BOOKING_FIELDS +
        ' FROM PW_Assignments__r ORDER BY Id) FROM PW_Shift__c WHERE Id = :shiftId';
    private static final String SHIFT_ONLY = 'SELECT ' + SHIFT_FIELDS + ' FROM PW_Shift__c WHERE Id = :shiftId';
    private static final String SHIFT_BY_CODE =
        'SELECT ' +
        SHIFT_FIELDS +
        ', PW_Location__r.PW_Geolocation__Latitude__s, PW_Location__r.PW_Geolocation__Longitude__s, ' +
        'PW_Location__r.PW_Geofence_Meters__c FROM PW_Shift__c WHERE PW_Check_In_Ref__c = :code LIMIT 2';
    private static final String BY_EMAIL = 'SELECT Id FROM Contact WHERE Email = :email ORDER BY CreatedDate ASC, Id ASC LIMIT :rows';
    private static final String BY_NAME_AND_PHONE =
        'SELECT Id FROM Contact WHERE FirstName = :firstName AND LastName = :lastName AND Phone = :phone ' +
        'ORDER BY CreatedDate ASC, Id ASC LIMIT :rows';
    private static final String ON_SHIFT =
        'SELECT ' +
        BOOKING_FIELDS +
        ' FROM PW_Assignment__c WHERE PW_Shift__c = :shiftId AND PW_Contact__c = :contactId ORDER BY CreatedDate ASC, Id ASC';
    private static final String CURRENT_WAIVERS =
        'SELECT COUNT() FROM PW_Waiver_Acceptance__c WHERE PW_Contact__c = :contactId AND PW_Status__c = :valid ' +
        'AND (PW_Expires_On__c = NULL OR PW_Expires_On__c >= :today)';

    private final AccessLevel mode;

    /** Reads in user mode, for staff. */
    public PW_HoursRosterSelector() {
        this(AccessLevel.USER_MODE);
    }

    /**
     * Reads with the given access level.
     * @param mode USER_MODE for staff; SYSTEM_MODE only from `PW_HoursRosterSystem`
     */
    public PW_HoursRosterSelector(AccessLevel mode) {
        this.mode = mode;
    }

    /**
     * Assignments with their shift's times, time zone, lead, and who approves its hours, for roster
     * actions. One query.
     * @param assignmentIds the Assignments
     * @return the Assignments found, by Id
     */
    public Map<Id, PW_Assignment__c> selectForRoster(Set<Id> assignmentIds) {
        return new Map<Id, PW_Assignment__c>(
            (List<PW_Assignment__c>) run(FOR_ROSTER, new Map<String, Object>{ 'ids' => assignmentIds })
        );
    }

    /**
     * A shift with its time zone, lead, who approves its hours, and its whole roster. One query.
     * @param shiftId the Shift
     * @return the Shift with its Assignments, or null when it is not found
     */
    public PW_Shift__c selectShiftWithRoster(Id shiftId) {
        return (PW_Shift__c) first(run(SHIFT_WITH_ROSTER, new Map<String, Object>{ 'shiftId' => shiftId }));
    }

    /**
     * A shift with its times, time zone, and lead, for a walk-in.
     * @param shiftId the Shift
     * @return the Shift, or null when it is not found
     */
    public PW_Shift__c selectShift(Id shiftId) {
        return (PW_Shift__c) first(run(SHIFT_ONLY, new Map<String, Object>{ 'shiftId' => shiftId }));
    }

    /**
     * The shift whose QR code holds a check-in code, with its location's geofence.
     * @param code the check-in code
     * @return the Shift, or null when no shift, or more than one, has the code
     */
    public PW_Shift__c selectShiftByCode(String code) {
        List<SObject> found = run(SHIFT_BY_CODE, new Map<String, Object>{ 'code' => code });
        return found.size() == 1 ? (PW_Shift__c) found[0] : null;
    }

    /**
     * The person a walk-in may already be, by email address. The oldest record wins.
     * @param email the email address
     * @return the Contact, or null when there is none
     */
    public Contact selectContactByEmail(String email) {
        return (Contact) first(run(BY_EMAIL, new Map<String, Object>{ 'email' => email, 'rows' => MATCH_ROWS }));
    }

    /**
     * The person a walk-in may already be, by name and phone number. The oldest record wins.
     * @param firstName the first name
     * @param lastName the last name
     * @param phone the phone number, matched against Phone (Mobile is not readable to coordinators)
     * @return the Contact, or null when there is none
     */
    public Contact selectContactByNameAndPhone(String firstName, String lastName, String phone) {
        Map<String, Object> binds = new Map<String, Object>{
            'firstName' => firstName,
            'lastName' => lastName,
            'phone' => phone,
            'rows' => MATCH_ROWS
        };
        return (Contact) first(run(BY_NAME_AND_PHONE, binds));
    }

    /**
     * A person's assignments on one shift.
     * @param shiftId the Shift
     * @param contactId the Contact
     * @return the Assignments, oldest first
     */
    public List<PW_Assignment__c> selectOnShiftFor(Id shiftId, Id contactId) {
        return (List<PW_Assignment__c>) run(
            ON_SHIFT,
            new Map<String, Object>{ 'shiftId' => shiftId, 'contactId' => contactId }
        );
    }

    /**
     * Whether a person has a waiver signature that still counts today.
     * @param contactId the Contact
     * @return true when a Valid signature has not expired
     */
    public Boolean hasCurrentWaiver(Id contactId) {
        Map<String, Object> binds = new Map<String, Object>{
            'contactId' => contactId,
            'valid' => WAIVER_VALID,
            'today' => Date.today()
        };
        return Database.countQueryWithBinds(CURRENT_WAIVERS, binds, mode) > 0;
    }

    private List<SObject> run(String query, Map<String, Object> binds) {
        return Database.queryWithBinds(query, binds, mode);
    }

    private static SObject first(List<SObject> rows) {
        return rows.isEmpty() ? null : rows[0];
    }
}
