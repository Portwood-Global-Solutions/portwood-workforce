/**
 * Every query the Calendar part of the ShiftGeneration service makes. Each runs in user mode with
 * bind variables only; the query text is built from the constants in this class, never from input.
 */
public with sharing class PW_ShiftGenerationCalendarSelector {
    /** The most shifts one calendar answer holds (the operation's row budget). */
    public static final Integer MAX_CALENDAR_ROWS = 5000;
    /** Booking statuses that hold or wait for a place on a shift: the people a change or cancel tells. */
    public static final Set<String> ACTIVE_BOOKINGS = new Set<String>{ 'Requested', 'Confirmed', 'Waitlisted' };
    /** Registration statuses that still expect to come to an event. */
    public static final Set<String> ACTIVE_REGISTRATIONS = new Set<String>{ 'Registered', 'Waitlisted' };

    private static final String VIEW_FIELDS =
        'Id, Name, PW_Role__c, PW_Role__r.Name, PW_Role__r.PW_Program__c, PW_Role__r.PW_Program__r.Name, ' +
        'PW_Role__r.PW_Location__c, PW_Role__r.PW_Location__r.Name, PW_Start__c, PW_End__c, PW_Capacity__c, ' +
        'PW_Filled__c, PW_Open_Spots__c, PW_Open_Ended__c, PW_Status__c, PW_Visibility__c, PW_Location__c, ' +
        'PW_Location__r.Name, PW_Event__c, PW_Lead_Contact__c, PW_Lead_Contact__r.Name, PW_Lead_User__c, ' +
        'PW_Lead_User__r.Name, PW_Notes__c, PW_Shift_Pattern__r.PW_Location__c, PW_Shift_Pattern__r.PW_Location__r.Name';
    private static final String BOOKINGS = ', (SELECT Id, PW_Contact__c, PW_Status__c FROM PW_Assignments__r WHERE PW_Status__c IN :activeBookings)';
    private static final String AT_LOCATION = '(PW_Location__c IN :locationIds OR (PW_Location__c = NULL AND (PW_Shift_Pattern__r.PW_Location__c IN :locationIds OR (PW_Shift_Pattern__r.PW_Location__c = NULL AND PW_Role__r.PW_Location__c IN :locationIds))))';
    private static final String NOT_CANCELLED = 'PW_Status__c != \'Cancelled\'';
    private static final String ORDER_BY = ' ORDER BY PW_Start__c ASC, Id ASC';

    /**
     * Shifts with everything a ShiftView shows.
     * @param shiftIds the shifts to read
     * @return the shifts the running user can see, soonest first
     */
    public List<PW_Shift__c> selectViewsByIds(Set<Id> shiftIds) {
        if (shiftIds == null || shiftIds.isEmpty()) {
            return new List<PW_Shift__c>();
        }
        return query('', 'Id IN :shiftIds', new Map<String, Object>{ 'shiftIds' => shiftIds });
    }

    /**
     * Shifts with their view fields and their active bookings (PW_Assignments__r).
     * @param shiftIds the shifts to read
     * @return the shifts the running user can see, soonest first
     */
    public List<PW_Shift__c> selectWithBookings(Set<Id> shiftIds) {
        Map<String, Object> binds = new Map<String, Object>{
            'shiftIds' => shiftIds,
            'activeBookings' => ACTIVE_BOOKINGS
        };
        return query(BOOKINGS, 'Id IN :shiftIds', binds);
    }

    /**
     * Shifts that are not cancelled yet, with their view fields and their active bookings.
     * @param shiftIds the shifts to read
     * @return the shifts the running user can see that a cancel would change, soonest first
     */
    public List<PW_Shift__c> selectToCancel(Set<Id> shiftIds) {
        Map<String, Object> binds = new Map<String, Object>{
            'shiftIds' => shiftIds,
            'activeBookings' => ACTIVE_BOOKINGS
        };
        return query(BOOKINGS, 'Id IN :shiftIds AND ' + NOT_CANCELLED, binds);
    }

    /**
     * Shifts that start inside a time window, optionally limited to programs, locations, or a
     * chapter. A shift with no location of its own matches the location of its role.
     * @param filter the window and the optional filters
     * @return the matching shifts, soonest first, at most MAX_CALENDAR_ROWS
     */
    public List<PW_Shift__c> selectCalendar(CalendarFilter filter) {
        String condition = 'PW_Start__c >= :fromAt AND PW_Start__c < :toAt';
        Map<String, Object> binds = new Map<String, Object>{ 'fromAt' => filter.fromAt, 'toAt' => filter.toAt };
        if (!filter.programIds.isEmpty()) {
            condition += ' AND PW_Role__r.PW_Program__c IN :programIds';
            binds.put('programIds', filter.programIds);
        }
        if (!filter.locationIds.isEmpty()) {
            condition += ' AND ' + AT_LOCATION;
            binds.put('locationIds', filter.locationIds);
        }
        if (filter.chapterId != null) {
            condition += ' AND PW_Role__r.PW_Program__r.PW_Chapter__c = :chapterId';
            binds.put('chapterId', filter.chapterId);
        }
        return query('', condition, binds);
    }

    /**
     * Shifts at a location that start inside a time window and are not cancelled, with their active
     * bookings.
     * @param locationId the location; a shift with no location of its own uses its role's
     * @param fromAt the window's start
     * @param toAt the window's end, not included
     * @return the shifts, soonest first
     */
    public List<PW_Shift__c> selectOpenAtLocation(Id locationId, Datetime fromAt, Datetime toAt) {
        Map<String, Object> binds = new Map<String, Object>{
            'locationIds' => new Set<Id>{ locationId },
            'fromAt' => fromAt,
            'toAt' => toAt,
            'activeBookings' => ACTIVE_BOOKINGS
        };
        String condition = AT_LOCATION + ' AND PW_Start__c >= :fromAt AND PW_Start__c < :toAt AND ' + NOT_CANCELLED;
        return query(BOOKINGS, condition, binds);
    }

    /**
     * Open shifts in these roles that start later and still have spots, soonest first: the shifts a
     * cancel offers instead.
     * @param roleIds the roles
     * @param excludedIds shifts to leave out
     * @param after only shifts that start after this time
     * @return the shifts, soonest first, at most 200
     */
    public List<PW_Shift__c> selectAlternatives(Set<Id> roleIds, Set<Id> excludedIds, Datetime after) {
        Map<String, Object> binds = new Map<String, Object>{
            'roleIds' => roleIds,
            'excludedIds' => excludedIds,
            'after' => after,
            'maxRows' => 200
        };
        String condition =
            'PW_Role__c IN :roleIds AND Id NOT IN :excludedIds AND PW_Start__c > :after AND PW_Status__c = \'Open\' ' +
            'AND (PW_Open_Spots__c > 0 OR PW_Open_Ended__c = TRUE)';
        return query('', condition, binds);
    }

    /**
     * Closed dates that could close a shift: org-wide ones and those for the filter's locations or
     * programs, on the days from the filter's fromAt to its toAt, both included.
     * @param filter the days, locations, and programs
     * @return the closed dates
     */
    public List<PW_Closed_Date__c> selectClosedDates(CalendarFilter filter) {
        Date firstDay = filter.fromAt.date();
        Date lastDay = filter.toAt.date();
        Set<Id> locationIds = filter.locationIds;
        Set<Id> programIds = filter.programIds;
        return [
            SELECT Id, PW_Date__c, PW_Location__c, PW_Program__c
            FROM PW_Closed_Date__c
            WHERE
                PW_Date__c >= :firstDay
                AND PW_Date__c <= :lastDay
                AND (PW_Location__c IN :locationIds
                OR PW_Program__c IN :programIds
                OR (PW_Location__c = NULL
                AND PW_Program__c = NULL))
            WITH USER_MODE
            LIMIT 10000
        ];
    }

    /**
     * A location, if the running user can see it.
     * @param locationId the location
     * @return the location with its name, or null
     */
    public PW_Location__c selectLocation(Id locationId) {
        List<PW_Location__c> found = [
            SELECT Id, Name
            FROM PW_Location__c
            WHERE Id = :locationId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Events at a location that start inside a time window and are not cancelled or completed,
     * with their active registrations.
     * @param locationId the location
     * @param fromAt the window's start
     * @param toAt the window's end, not included
     * @return the events
     */
    public List<PW_Event__c> selectEventsAtLocation(Id locationId, Datetime fromAt, Datetime toAt) {
        Set<String> activeRegistrations = ACTIVE_REGISTRATIONS;
        return [
            SELECT
                Id,
                Name,
                PW_Status__c,
                (
                    SELECT Id, PW_Registrant__c, PW_Status__c
                    FROM PW_Registrations__r
                    WHERE PW_Status__c IN :activeRegistrations
                )
            FROM PW_Event__c
            WHERE
                PW_Location__c = :locationId
                AND PW_Start__c >= :fromAt
                AND PW_Start__c < :toAt
                AND PW_Status__c NOT IN ('Cancelled', 'Completed')
            WITH USER_MODE
            LIMIT 1000
        ];
    }

    private static List<PW_Shift__c> query(String children, String condition, Map<String, Object> binds) {
        if (!binds.containsKey('maxRows')) {
            binds.put('maxRows', MAX_CALENDAR_ROWS);
        }
        String soql =
            'SELECT ' +
            VIEW_FIELDS +
            children +
            ' FROM PW_Shift__c WHERE ' +
            condition +
            ORDER_BY +
            ' LIMIT :maxRows';
        return (List<PW_Shift__c>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * What the calendar asks for: a window of start times and optional filters. Empty sets mean
     * every program or location.
     */
    public class CalendarFilter {
        /** The window's start. */
        public Datetime fromAt;
        /** The window's end, not included. */
        public Datetime toAt;
        /** Programs to keep; empty keeps every program. */
        public Set<Id> programIds = new Set<Id>();
        /** Locations to keep; empty keeps every location. */
        public Set<Id> locationIds = new Set<Id>();
        /** The chapter to keep; null keeps every chapter. */
        public Id chapterId;
    }
}
