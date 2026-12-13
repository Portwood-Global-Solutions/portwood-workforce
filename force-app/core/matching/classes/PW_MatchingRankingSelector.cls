/**
 * Reads for the Ranking part of Matching, in user mode with bind variables. A person comes back
 * with only the skills the role wants and the availability for the shift's day, so one query
 * holds everything the scorer needs.
 */
public inherited sharing class PW_MatchingRankingSelector {
    /** Bookings that hold a person's time. */
    private static final Set<String> HOLDING = new Set<String>{ 'Requested', 'Confirmed', 'Checked In' };
    /** The most active volunteers one ranking looks at. */
    @TestVisible
    private static final Integer MAX_POOL = 2000;
    private static final String PEOPLE =
        'SELECT Id, Name, PW_Volunteer_Status__c, PW_Reliability_Score__c, PW_Last_Shift_Date__c, ' +
        'MailingLatitude, MailingLongitude, ' +
        '(SELECT PW_Skill__c, PW_Level__c FROM PW_Volunteer_Skills__r WHERE PW_Skill__c IN :skillIds), ' +
        '(SELECT PW_Start_Time__c, PW_End_Time__c, PW_Effective_From__c, PW_Effective_To__c ' +
        'FROM PW_Availability__r WHERE PW_Day_Of_Week__c = :day) ' +
        'FROM Contact WHERE ';

    /**
     * A shift with its times, role, and where it happens (the shift's location, else the role's).
     * @param shiftId the shift
     * @return the shift, or null when it does not exist or the user cannot see it
     */
    public PW_Shift__c selectShift(Id shiftId) {
        List<PW_Shift__c> rows = [
            SELECT
                Id,
                PW_Start__c,
                PW_End__c,
                PW_Role__c,
                PW_Location__r.PW_Geolocation__Latitude__s,
                PW_Location__r.PW_Geolocation__Longitude__s,
                PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Location__r.PW_Geolocation__Latitude__s,
                PW_Role__r.PW_Location__r.PW_Geolocation__Longitude__s,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH USER_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * The skills a role would like, with how much each counts.
     * @param roleId the role
     * @return its role skills
     */
    public List<PW_Role_Skill__c> selectRoleSkills(Id roleId) {
        return [
            SELECT PW_Skill__c, PW_Importance__c
            FROM PW_Role_Skill__c
            WHERE PW_Role__c = :roleId
            WITH USER_MODE
            ORDER BY Id
            LIMIT 200
        ];
    }

    /**
     * People by Id, with the wanted skills and the day's availability.
     * @param contactIds the people
     * @param skillIds the skills the role wants
     * @param day the shift's day of the week, such as Saturday
     * @return the people the user can see, by name
     */
    public List<Contact> selectPeople(Set<Id> contactIds, Set<Id> skillIds, String day) {
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'skillIds' => skillIds,
            'day' => day
        };
        return Database.queryWithBinds(PEOPLE + 'Id IN :contactIds ORDER BY Name, Id', binds, AccessLevel.USER_MODE);
    }

    /**
     * Active volunteers, with the wanted skills and the day's availability.
     * @param skillIds the skills the role wants
     * @param day the shift's day of the week
     * @return at most MAX_POOL active volunteers the user can see
     */
    public List<Contact> selectActiveVolunteers(Set<Id> skillIds, String day) {
        Map<String, Object> binds = new Map<String, Object>{
            'skillIds' => skillIds,
            'day' => day,
            'active' => 'Active'
        };
        String soql = PEOPLE + 'PW_Volunteer_Status__c = :active ORDER BY Name, Id LIMIT ' + MAX_POOL;
        return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * People whose time is taken during a shift: booked on it, or on another shift that overlaps it.
     * @param contactIds the people to check, or null for anyone
     * @param shift the shift
     * @return the busy people's Ids
     */
    public Set<Id> selectBusy(Set<Id> contactIds, PW_Shift__c shift) {
        Set<Id> busy = new Set<Id>();
        Datetime startsAt = shift.PW_Start__c;
        Datetime endsAt = shift.PW_End__c == null ? shift.PW_Start__c : shift.PW_End__c;
        Id shiftId = shift.Id;
        for (PW_Assignment__c booking : [
            SELECT PW_Contact__c
            FROM PW_Assignment__c
            WHERE
                PW_Status__c IN :HOLDING
                AND PW_Contact__c != NULL
                AND (PW_Shift__c = :shiftId
                OR (PW_Shift__r.PW_Start__c < :endsAt
                AND PW_Shift__r.PW_End__c > :startsAt))
            WITH USER_MODE
            LIMIT 10000
        ]) {
            busy.add(booking.PW_Contact__c);
        }
        if (contactIds != null) {
            busy.retainAll(contactIds);
        }
        return busy;
    }
}
