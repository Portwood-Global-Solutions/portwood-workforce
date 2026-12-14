/**
 * The one read behind PW_HoursRules (HRS-015): people with the hours that count toward some days.
 *
 * Why without sharing: kiosk check-outs (KSK-002, KSK-008), a lead's roster (HRS-001) and the
 * portal's own hours (HRS-002) run as a kiosk, guest-like or portal user who cannot see the person's
 * other hours, yet the daily limit must count all of them. Those callers check who may act first
 * (the kiosk's place and day, the lead's shift, the session's own Contact) and pass SYSTEM_MODE; the
 * answer only feeds the day's totals. Staff pass USER_MODE, which applies their sharing and field
 * access whatever this class says. Values always go in bind variables.
 */
public without sharing class PW_HoursRulesSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final String PEOPLE_WITH_HOURS =
        'SELECT Id, Name,' +
        ' (SELECT PW_Date__c, PW_Hours__c FROM PW_Time_Entries__r' +
        ' WHERE PW_Date__c >= :fromDay AND PW_Date__c <= :toDay AND PW_Status__c != :rejected),' +
        ' (SELECT PW_Hours__c, PW_Shift__r.PW_Start__c FROM PW_Assignments__r' +
        ' WHERE PW_Hours__c != NULL AND PW_Hours_Status__c != :rejected' +
        ' AND PW_Shift__r.PW_Start__c >= :fromAt AND PW_Shift__r.PW_Start__c < :toAt)' +
        ' FROM Contact WHERE Id IN :contactIds LIMIT :maxRows';

    /**
     * Reads people with their Time Entries on the days and shift hours on shifts that start near
     * them, leaving out rejected hours, in one query.
     * @param contactIds the people
     * @param days the first and last day
     * @param mode USER_MODE for staff, SYSTEM_MODE for a caller that already checked who may act
     * @return the people with their Name, Time Entries and Assignments
     */
    public static List<Contact> withHoursNear(Set<Id> contactIds, PW_DateRangeDto days, AccessLevel mode) {
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'fromDay' => days.startDate,
            'toDay' => days.endDate,
            'fromAt' => Datetime.newInstance(days.startDate.addDays(-1), Time.newInstance(0, 0, 0, 0)),
            'toAt' => Datetime.newInstance(days.endDate.addDays(2), Time.newInstance(0, 0, 0, 0)),
            'rejected' => PW_HoursRules.REJECTED,
            'maxRows' => MAX_ROWS
        };
        return (List<Contact>) Database.queryWithBinds(PEOPLE_WITH_HOURS, binds, mode);
    }
}
