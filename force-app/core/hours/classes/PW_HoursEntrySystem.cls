/**
 * System-mode reads and writes for the Entry part of the Hours service.
 *
 * Why without sharing and system mode, in two cases only:
 * - The portal. In small org mode the portal runs as the site guest user, which by design has no
 *   object or field access and no sharing (CLAUDE.md, guest-safe endpoints), yet a signed-in person
 *   must see and submit their own hours. The generated PW_GuestHoursResource resolves the session
 *   through PW_IdentityResolver and checks its self scope before PW_HoursEntryService runs, and
 *   every portal method here takes only the Contact that session resolved to; a placement Id from
 *   the client is read only to check that it belongs to that Contact.
 * - The rollup. A person's totals (Lifetime Hours, Hours This Year, Shifts Completed, No-Shows,
 *   First Service Date, Last Shift Date) are system-managed fields no user may edit, and they must
 *   count every approved hour whoever can see it. The nightly job and the staff operations that
 *   change hours bring them up to date here.
 * Values always go in bind variables.
 */
public without sharing class PW_HoursEntrySystem {
    private static final Integer MAX_ROWS = 2000;
    private static final Integer ROLLUP_ROWS = 40000;
    private static final Set<String> SERVED = new Set<String>{ 'Completed', 'No Show' };

    /**
     * Reads one person with their hours near one day, for the daily limit.
     * @param contactId the signed-in person
     * @param day the day of the new hours
     * @return the person with Time Entries and Assignments near that day, or null
     */
    public Contact withHoursNear(Id contactId, Date day) {
        Datetime fromAt = Datetime.newInstance(day.addDays(-1), Time.newInstance(0, 0, 0, 0));
        Datetime toAt = Datetime.newInstance(day.addDays(2), Time.newInstance(0, 0, 0, 0));
        List<Contact> found = [
            SELECT
                Id,
                Name,
                (
                    SELECT PW_Date__c, PW_Hours__c
                    FROM PW_Time_Entries__r
                    WHERE PW_Date__c = :day AND PW_Status__c != 'Rejected'
                ),
                (
                    SELECT PW_Hours__c, PW_Shift__r.PW_Start__c
                    FROM PW_Assignments__r
                    WHERE
                        PW_Hours__c != NULL
                        AND PW_Hours_Status__c != 'Rejected'
                        AND PW_Shift__r.PW_Start__c >= :fromAt
                        AND PW_Shift__r.PW_Start__c < :toAt
                )
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads one placement, to check it belongs to the signed-in person and to find its program.
     * @param placementId the placement the client sent
     * @return the placement, or null
     */
    public PW_Placement__c placement(Id placementId) {
        List<PW_Placement__c> found = [
            SELECT
                Id,
                PW_Contact__c,
                PW_Chapter__c,
                PW_Role__r.PW_Program__c,
                PW_Role__r.PW_Program__r.Name,
                PW_Role__r.PW_Program__r.PW_Chapter__c,
                PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c
            FROM PW_Placement__c
            WHERE Id = :placementId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads one program, for its name, chapter, and who approves its hours.
     * @param programId the program the client sent
     * @return the program, or null
     */
    public PW_Program__c program(Id programId) {
        List<PW_Program__c> found = [
            SELECT Id, Name, PW_Chapter__c, PW_Hours_Approval_Mode__c
            FROM PW_Program__c
            WHERE Id = :programId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Saves the signed-in person's new Time Entry.
     * @param entry the entry, already checked
     */
    public void insertEntry(PW_Time_Entry__c entry) {
        Database.insert(entry, true, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads one person's shift hours in a date range, newest first.
     * @param contactId the signed-in person
     * @param range the days, already checked
     * @return the Assignments with hours
     */
    public List<PW_Assignment__c> myShiftHours(Id contactId, PW_DateRangeDto range) {
        Datetime fromAt = Datetime.newInstance(range.startDate, Time.newInstance(0, 0, 0, 0));
        Datetime toAt = Datetime.newInstance(range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__r.Name,
                PW_Shift__r.PW_Role__r.PW_Program__r.Name
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Hours__c != NULL
                AND PW_Shift__r.PW_Start__c >= :fromAt
                AND PW_Shift__r.PW_Start__c < :toAt
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_Start__c DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads one person's Time Entries in a date range, newest first.
     * @param contactId the signed-in person
     * @param range the days, already checked
     * @return the Time Entries
     */
    public List<PW_Time_Entry__c> myTimeEntries(Id contactId, PW_DateRangeDto range) {
        Date fromDay = range.startDate;
        Date toDay = range.endDate;
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Date__c,
                PW_Hours__c,
                PW_Description__c,
                PW_Program__r.Name,
                PW_Status__c
            FROM PW_Time_Entry__c
            WHERE PW_Contact__c = :contactId AND PW_Date__c >= :fromDay AND PW_Date__c <= :toDay
            WITH SYSTEM_MODE
            ORDER BY PW_Date__c DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the rolled-up totals of some people.
     * @param contactIds the people
     * @return the people with their totals, by Id
     */
    public Map<Id, Contact> totals(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    PW_Hours_This_Year__c,
                    PW_Lifetime_Hours__c,
                    PW_Shifts_Completed__c,
                    PW_No_Show_Count__c,
                    PW_First_Service_Date__c,
                    PW_Last_Shift_Date__c
                FROM Contact
                WHERE Id IN :contactIds
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ]
        );
    }

    /**
     * Reads every finished or missed shift of some people, for the rollup.
     * @param contactIds the people
     * @return the Assignments
     */
    public List<PW_Assignment__c> servedShifts(Set<Id> contactIds) {
        return [
            SELECT PW_Contact__c, PW_Status__c, PW_Hours__c, PW_Hours_Status__c, PW_Shift__r.PW_Start__c
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :SERVED
            WITH SYSTEM_MODE
            LIMIT :ROLLUP_ROWS
        ];
    }

    /**
     * Adds up the approved Time Entries of some people, by person and year.
     * @param contactIds the people
     * @return one row per person and year: hours, first day, and last day
     */
    public List<AggregateResult> approvedEntryTotals(Set<Id> contactIds) {
        return [
            SELECT
                PW_Contact__c person,
                CALENDAR_YEAR(PW_Date__c) year,
                SUM(PW_Hours__c) hours,
                MIN(PW_Date__c) firstDay,
                MAX(PW_Date__c) lastDay
            FROM PW_Time_Entry__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c = 'Approved'
            WITH SYSTEM_MODE
            GROUP BY PW_Contact__c, CALENDAR_YEAR(PW_Date__c)
            LIMIT :ROLLUP_ROWS
        ];
    }

    /**
     * Saves new totals. A person deleted meanwhile is skipped.
     * @param people the people with their new totals
     * @return how many were saved
     */
    public Integer saveTotals(List<Contact> people) {
        Integer saved = 0;
        for (Database.SaveResult result : Database.update(people, false, AccessLevel.SYSTEM_MODE)) {
            saved += result.isSuccess() ? 1 : 0;
        }
        return saved;
    }
}
