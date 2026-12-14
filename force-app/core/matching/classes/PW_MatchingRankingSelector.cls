/**
 * Reads for the Ranking part of Matching, in user mode with bind variables. A person comes back
 * with only the skills the role wants and the availability for the shift's day, so one query
 * holds everything the scorer needs. PW_MatchingRankingSystem runs the same reads in system mode
 * for system callers.
 */
public inherited sharing virtual class PW_MatchingRankingSelector {
    /** Bookings that hold a person's time. */
    private static final Set<String> HOLDING = new Set<String>{ 'Requested', 'Confirmed', 'Checked In' };
    /** The most active volunteers one ranking looks at. */
    @TestVisible
    private static final Integer MAX_POOL = 2000;
    private static final String SHIFT_SOQL =
        'SELECT Id, PW_Start__c, PW_End__c, PW_Role__c, ' +
        'PW_Location__r.PW_Geolocation__Latitude__s, PW_Location__r.PW_Geolocation__Longitude__s, ' +
        'PW_Location__r.PW_Time_Zone__c, PW_Role__r.PW_Location__r.PW_Geolocation__Latitude__s, ' +
        'PW_Role__r.PW_Location__r.PW_Geolocation__Longitude__s, PW_Role__r.PW_Location__r.PW_Time_Zone__c ' +
        'FROM PW_Shift__c WHERE ';
    private static final String ROLE_SKILLS_BULK_SOQL =
        'SELECT PW_Role__c, PW_Skill__c, PW_Importance__c FROM PW_Role_Skill__c ' +
        'WHERE PW_Role__c IN :roleIds ORDER BY Id LIMIT 2000';
    private static final String BOOKINGS_SOQL =
        'SELECT PW_Contact__c, PW_Shift__c, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c FROM PW_Assignment__c ' +
        'WHERE PW_Status__c IN :holding AND PW_Contact__c IN :contactIds ' +
        'AND (PW_Shift__c IN :shiftIds OR (PW_Shift__r.PW_Start__c < :lastEnd AND PW_Shift__r.PW_End__c > :firstStart)) ' +
        'ORDER BY Id LIMIT 10000';
    private static final String ROLE_SKILLS_SOQL = 'SELECT PW_Skill__c, PW_Importance__c FROM PW_Role_Skill__c WHERE PW_Role__c = :roleId ORDER BY Id LIMIT 200';
    private static final String PEOPLE_SOQL =
        'SELECT Id, Name, PW_Volunteer_Status__c, PW_Reliability_Score__c, PW_Last_Shift_Date__c, ' +
        'MailingLatitude, MailingLongitude, ' +
        '(SELECT PW_Skill__c, PW_Level__c FROM PW_Skills__r WHERE PW_Skill__c IN :skillIds), ' +
        '(SELECT PW_Day_Of_Week__c, PW_Start_Time__c, PW_End_Time__c, PW_Effective_From__c, PW_Effective_To__c ' +
        'FROM PW_Availability__r WHERE PW_Day_Of_Week__c IN :days) ' +
        'FROM Contact WHERE ';
    private static final String BUSY_SOQL =
        'SELECT PW_Contact__c FROM PW_Assignment__c WHERE PW_Status__c IN :holding AND PW_Contact__c != NULL ' +
        'AND (PW_Shift__c = :shiftId OR (PW_Shift__r.PW_Start__c < :endsAt AND PW_Shift__r.PW_End__c > :startsAt)) ' +
        'LIMIT 10000';

    /**
     * How the reads run: user mode here.
     * @return the access level for every read
     */
    protected virtual AccessLevel mode() {
        return AccessLevel.USER_MODE;
    }

    /**
     * A shift with its times, role, and where it happens (the shift's location, else the role's).
     * @param shiftId the shift
     * @return the shift, or null when it does not exist or cannot be seen
     */
    public virtual PW_Shift__c selectShift(Id shiftId) {
        List<PW_Shift__c> rows = Database.queryWithBinds(
            SHIFT_SOQL + 'Id = :shiftId LIMIT 1',
            new Map<String, Object>{ 'shiftId' => shiftId },
            mode()
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * The skills a role would like, with how much each counts.
     * @param roleId the role
     * @return its role skills
     */
    public virtual List<PW_Role_Skill__c> selectRoleSkills(Id roleId) {
        return Database.queryWithBinds(ROLE_SKILLS_SOQL, new Map<String, Object>{ 'roleId' => roleId }, mode());
    }

    /**
     * Shifts by Id, with their times, roles, and where they happen (A31, for scoreForShifts).
     * @param shiftIds the shifts, at most 50
     * @return the shifts that exist and can be seen
     */
    public virtual List<PW_Shift__c> selectShifts(Set<Id> shiftIds) {
        return Database.queryWithBinds(
            SHIFT_SOQL + 'Id IN :shiftIds ORDER BY Id LIMIT 200',
            new Map<String, Object>{ 'shiftIds' => shiftIds },
            mode()
        );
    }

    /**
     * The skills several roles would like, with how much each counts.
     * @param roleIds the roles
     * @return their role skills
     */
    public virtual List<PW_Role_Skill__c> selectRoleSkills(Set<Id> roleIds) {
        return Database.queryWithBinds(ROLE_SKILLS_BULK_SOQL, new Map<String, Object>{ 'roleIds' => roleIds }, mode());
    }

    /**
     * People by Id, with the wanted skills and their availability on the given days.
     * @param contactIds the people
     * @param skillIds the skills the roles want
     * @param days the shifts' days of the week, such as Saturday
     * @return the people that can be seen, by name
     */
    public virtual List<Contact> selectPeople(Set<Id> contactIds, Set<Id> skillIds, Set<String> days) {
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'skillIds' => skillIds,
            'days' => days
        };
        return Database.queryWithBinds(PEOPLE_SOQL + 'Id IN :contactIds ORDER BY Name, Id', binds, mode());
    }

    /**
     * The people's bookings that hold their time on any of the shifts, or between the first
     * shift's start and the last one's end. The caller works out which shift each one overlaps.
     * @param contactIds the people
     * @param shifts the shifts
     * @return the bookings, with their shift's times
     */
    public virtual List<PW_Assignment__c> selectBookings(Set<Id> contactIds, List<PW_Shift__c> shifts) {
        Datetime firstStart;
        Datetime lastEnd;
        for (PW_Shift__c shift : shifts) {
            Datetime endsAt = shift.PW_End__c == null ? shift.PW_Start__c : shift.PW_End__c;
            firstStart = firstStart == null || shift.PW_Start__c < firstStart ? shift.PW_Start__c : firstStart;
            lastEnd = lastEnd == null || endsAt > lastEnd ? endsAt : lastEnd;
        }
        Map<String, Object> binds = new Map<String, Object>{
            'holding' => HOLDING,
            'contactIds' => contactIds,
            'shiftIds' => new Map<Id, PW_Shift__c>(shifts).keySet(),
            'firstStart' => firstStart,
            'lastEnd' => lastEnd
        };
        return Database.queryWithBinds(BOOKINGS_SOQL, binds, mode());
    }

    /**
     * Active volunteers, with the wanted skills and the day's availability.
     * @param skillIds the skills the role wants
     * @param day the shift's day of the week
     * @return at most MAX_POOL active volunteers that can be seen
     */
    public List<Contact> selectActiveVolunteers(Set<Id> skillIds, String day) {
        Map<String, Object> binds = new Map<String, Object>{
            'skillIds' => skillIds,
            'days' => new Set<String>{ day },
            'active' => 'Active'
        };
        String soql = PEOPLE_SOQL + 'PW_Volunteer_Status__c = :active ORDER BY Name, Id LIMIT ' + MAX_POOL;
        return Database.queryWithBinds(soql, binds, mode());
    }

    /**
     * People whose time is taken during a shift: booked on it, or on another shift that overlaps it.
     * @param contactIds the people to check
     * @param shift the shift
     * @return the busy people's Ids
     */
    public virtual Set<Id> selectBusy(Set<Id> contactIds, PW_Shift__c shift) {
        Map<String, Object> binds = new Map<String, Object>{
            'holding' => HOLDING,
            'shiftId' => shift.Id,
            'startsAt' => shift.PW_Start__c,
            'endsAt' => shift.PW_End__c == null ? shift.PW_Start__c : shift.PW_End__c
        };
        Set<Id> busy = new Set<Id>();
        for (PW_Assignment__c booking : (List<PW_Assignment__c>) Database.queryWithBinds(BUSY_SOQL, binds, mode())) {
            busy.add(booking.PW_Contact__c);
        }
        busy.retainAll(contactIds);
        return busy;
    }
}
