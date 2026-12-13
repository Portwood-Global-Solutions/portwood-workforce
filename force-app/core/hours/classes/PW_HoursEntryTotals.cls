/**
 * Adds up a person's hours for the rollup, and turns the rolled-up fields into totals. Approved
 * hours count: shift hours with Hours Status Approved on a Completed Assignment, and Time Entries
 * with Status Approved. The year starts on January 1.
 */
public with sharing class PW_HoursEntryTotals {
    private static final String SETTINGS_RECORD = 'Default';
    private static final Decimal DEFAULT_HOUR_VALUE = 34.79;
    private static final Decimal DEFAULT_DAILY_LIMIT = 12;

    private final Integer thisYear = Date.today().year();
    private final Map<Id, Contact> fresh = new Map<Id, Contact>();

    /**
     * Starts every person at zero.
     * @param contactIds the people
     */
    public PW_HoursEntryTotals(Set<Id> contactIds) {
        for (Id contactId : contactIds) {
            fresh.put(
                contactId,
                new Contact(
                    Id = contactId,
                    PW_Lifetime_Hours__c = 0,
                    PW_Hours_This_Year__c = 0,
                    PW_Shifts_Completed__c = 0,
                    PW_No_Show_Count__c = 0
                )
            );
        }
    }

    /**
     * Counts finished and missed shifts and their approved hours.
     * @param shifts Completed and No Show Assignments of these people
     */
    public void addShifts(List<PW_Assignment__c> shifts) {
        for (PW_Assignment__c shift : shifts) {
            Contact person = fresh.get(shift.PW_Contact__c);
            if (shift.PW_Status__c == 'No Show') {
                person.PW_No_Show_Count__c += 1;
                continue;
            }
            Date day = shift.PW_Shift__r?.PW_Start__c?.date();
            person.PW_Shifts_Completed__c += 1;
            served(person, day);
            if (shift.PW_Hours_Status__c == 'Approved') {
                addHours(person, shift.PW_Hours__c, day?.year());
            }
        }
    }

    /**
     * Counts approved Time Entries.
     * @param rows one row per person and year: person, year, hours, firstDay, lastDay
     */
    public void addEntries(List<AggregateResult> rows) {
        for (AggregateResult row : rows) {
            Contact person = fresh.get((Id) row.get('person'));
            addHours(person, (Decimal) row.get('hours'), (Integer) row.get('year'));
            served(person, (Date) row.get('firstDay'));
            served(person, (Date) row.get('lastDay'));
        }
    }

    /**
     * The people whose totals differ from what is saved.
     * @param saved the people as saved now, by Id
     * @return the people to update, with their new totals
     */
    public List<Contact> changedFrom(Map<Id, Contact> saved) {
        List<Contact> changed = new List<Contact>();
        for (Contact person : fresh.values()) {
            Contact before = saved.get(person.Id);
            if (before != null && differs(before, person)) {
                changed.add(person);
            }
        }
        return changed;
    }

    /**
     * Turns a person's rolled-up fields into totals.
     * @param person the person with their rolled-up fields
     * @return the totals, with the value of their time
     */
    public static PW_HoursTotalsDto toTotals(Contact person) {
        PW_HoursTotalsDto totals = new PW_HoursTotalsDto();
        totals.contactId = person.Id;
        totals.hoursThisYear = person.PW_Hours_This_Year__c ?? 0;
        totals.lifetimeHours = person.PW_Lifetime_Hours__c ?? 0;
        totals.shiftsCompleted = (person.PW_Shifts_Completed__c ?? 0).intValue();
        totals.noShows = (person.PW_No_Show_Count__c ?? 0).intValue();
        totals.valueOfTime = (totals.lifetimeHours * hourValue()).setScale(2, System.RoundingMode.HALF_UP);
        totals.firstServedOn = person.PW_First_Service_Date__c;
        totals.lastServedOn = person.PW_Last_Shift_Date__c;
        return totals;
    }

    /**
     * The dollar value of one hour, from Portwood Settings.
     * @return the value of an hour
     */
    public static Decimal hourValue() {
        return settings()?.PW_Volunteer_Hour_Value__c ?? DEFAULT_HOUR_VALUE;
    }

    /**
     * The most hours one person may have on one day, from Portwood Settings.
     * @return the daily limit
     */
    public static Decimal dailyLimit() {
        return settings()?.PW_Daily_Hours_Limit__c ?? DEFAULT_DAILY_LIMIT;
    }

    /**
     * Who approves hours in the org, from Portwood Settings.
     * @return Automatic, Coordinator, or Shift Lead
     */
    public static String approvalMode() {
        return settings()?.PW_Hours_Approval_Mode__c ?? 'Coordinator';
    }

    private static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    private void addHours(Contact person, Decimal hours, Integer year) {
        if (hours == null) {
            return;
        }
        person.PW_Lifetime_Hours__c += hours;
        if (year == thisYear) {
            person.PW_Hours_This_Year__c += hours;
        }
    }

    private static void served(Contact person, Date day) {
        if (day == null) {
            return;
        }
        if (person.PW_First_Service_Date__c == null || day < person.PW_First_Service_Date__c) {
            person.PW_First_Service_Date__c = day;
        }
        if (person.PW_Last_Shift_Date__c == null || day > person.PW_Last_Shift_Date__c) {
            person.PW_Last_Shift_Date__c = day;
        }
    }

    private static Boolean differs(Contact before, Contact after) {
        return before.PW_Lifetime_Hours__c != after.PW_Lifetime_Hours__c ||
            before.PW_Hours_This_Year__c != after.PW_Hours_This_Year__c ||
            before.PW_Shifts_Completed__c != after.PW_Shifts_Completed__c ||
            before.PW_No_Show_Count__c != after.PW_No_Show_Count__c ||
            before.PW_First_Service_Date__c != after.PW_First_Service_Date__c ||
            before.PW_Last_Shift_Date__c != after.PW_Last_Shift_Date__c;
    }
}
