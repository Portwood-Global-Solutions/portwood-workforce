/**
 * Every query the Calendar part of the ShiftGeneration service makes. Each runs in user mode with
 * bind variables only; the query text is built from the constants in this class, never from input.
 */
public with sharing class PW_ShiftGenerationCalendarSelector {
    /** The most shifts one calendar answer holds (the operation's row budget). */
    public static final Integer MAX_CALENDAR_ROWS = 5000;

    private static final String VIEW_FIELDS =
        'Id, Name, PW_Role__c, PW_Role__r.Name, PW_Role__r.PW_Program__c, PW_Role__r.PW_Program__r.Name, ' +
        'PW_Role__r.PW_Location__c, PW_Role__r.PW_Location__r.Name, PW_Start__c, PW_End__c, PW_Capacity__c, ' +
        'PW_Filled__c, PW_Open_Spots__c, PW_Open_Ended__c, PW_Status__c, PW_Visibility__c, PW_Location__c, ' +
        'PW_Location__r.Name, PW_Event__c, PW_Lead_Contact__c, PW_Lead_Contact__r.Name, PW_Lead_User__c, ' +
        'PW_Lead_User__r.Name, PW_Shift_Pattern__c';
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
        return query('Id IN :shiftIds', new Map<String, Object>{ 'shiftIds' => shiftIds }, null);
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
            condition += ' AND (PW_Location__c IN :locationIds OR (PW_Location__c = NULL AND PW_Role__r.PW_Location__c IN :locationIds))';
            binds.put('locationIds', filter.locationIds);
        }
        if (filter.chapterId != null) {
            condition += ' AND PW_Role__r.PW_Program__r.PW_Chapter__c = :chapterId';
            binds.put('chapterId', filter.chapterId);
        }
        return query(condition, binds, MAX_CALENDAR_ROWS);
    }

    private static List<PW_Shift__c> query(String condition, Map<String, Object> binds, Integer maxRows) {
        String soql = 'SELECT ' + VIEW_FIELDS + ' FROM PW_Shift__c WHERE ' + condition + ORDER_BY;
        if (maxRows != null) {
            soql += ' LIMIT ' + maxRows;
        }
        return (List<PW_Shift__c>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * What the calendar asks for: a window of start times and optional filters. Empty sets mean
     * every program or location.
     */
    public class CalendarFilter {
        public Datetime fromAt;
        public Datetime toAt;
        public Set<Id> programIds = new Set<Id>();
        public Set<Id> locationIds = new Set<Id>();
        public Id chapterId;
    }
}
