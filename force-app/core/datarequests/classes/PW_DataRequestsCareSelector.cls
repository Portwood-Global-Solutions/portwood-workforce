/**
 * Every query of the Data Requests Care part: what the retention purge removes, and the records a
 * Contact merge leaves on the losing Ids. Each query runs in user mode with bind variables; the
 * nightly job runs as the admin who scheduled it.
 */
public inherited sharing class PW_DataRequestsCareSelector {
    /** The most rows of each kind one purge pass reads. */
    public static final Integer PAGE = 200;
    private static final Integer MAX_ROWS = 2000;

    /**
     * Declined applications reviewed before the cutoff.
     * @param cutoff the oldest review time to keep
     * @return up to one page of applications
     */
    public List<PW_Application__c> declinedApplicationsBefore(Datetime cutoff) {
        return [
            SELECT Id
            FROM PW_Application__c
            WHERE PW_Status__c = 'Declined' AND PW_Reviewed_On__c < :cutoff
            WITH USER_MODE
            LIMIT :PAGE
        ];
    }

    /**
     * Messages sent before the cutoff, or never sent and made before it.
     * @param cutoff the oldest time to keep
     * @return up to one page of messages
     */
    public List<PW_Message__c> messagesBefore(Datetime cutoff) {
        return [
            SELECT Id
            FROM PW_Message__c
            WHERE PW_Sent_At__c < :cutoff OR (PW_Sent_At__c = NULL AND CreatedDate < :cutoff)
            WITH USER_MODE
            LIMIT :PAGE
        ];
    }

    /**
     * Registrations on events that ended before the cutoff.
     * @param cutoff the oldest event end to keep
     * @return up to one page of registrations
     */
    public List<PW_Registration__c> registrationsEndedBefore(Datetime cutoff) {
        return [
            SELECT Id
            FROM PW_Registration__c
            WHERE PW_Event__r.PW_End__c < :cutoff
            WITH USER_MODE
            LIMIT :PAGE
        ];
    }

    /**
     * Error logs from before the cutoff.
     * @param cutoff the oldest time to keep
     * @return up to one page of error logs
     */
    public List<PW_Error_Log__c> errorLogsBefore(Datetime cutoff) {
        return [SELECT Id FROM PW_Error_Log__c WHERE PW_Occurred_At__c < :cutoff WITH USER_MODE LIMIT :PAGE];
    }

    /**
     * Time entries on any of these people.
     * @param contactIds people
     * @return the time entries
     */
    public List<PW_Time_Entry__c> timeEntriesOf(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c
            FROM PW_Time_Entry__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Assignments on any of these people.
     * @param contactIds people
     * @return the assignments
     */
    public List<PW_Assignment__c> assignmentsOf(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Registrations made by any of these people.
     * @param contactIds people
     * @return the registrations
     */
    public List<PW_Registration__c> registrationsOf(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Registrant__c
            FROM PW_Registration__c
            WHERE PW_Registrant__c IN :contactIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Applications from any of these people.
     * @param contactIds people
     * @return the applications
     */
    public List<PW_Application__c> applicationsOf(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c
            FROM PW_Application__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Approved hours per person from time entries and assignments, and completed shifts.
     * @param contactIds people
     * @return the totals by Contact Id, with a zero entry for each person
     */
    public Map<Id, Totals> totalsOf(Set<Id> contactIds) {
        Map<Id, Totals> totals = new Map<Id, Totals>();
        for (Id contactId : contactIds) {
            totals.put(contactId, new Totals());
        }
        for (AggregateResult row : [
            SELECT PW_Contact__c person, SUM(PW_Hours__c) hours
            FROM PW_Time_Entry__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c = 'Approved'
            WITH USER_MODE
            GROUP BY PW_Contact__c
            LIMIT :MAX_ROWS
        ]) {
            totals.get((Id) row.get('person')).add((Decimal) row.get('hours'), 0);
        }
        for (AggregateResult row : [
            SELECT
                PW_Contact__c person,
                PW_Status__c status,
                PW_Hours_Status__c hoursStatus,
                SUM(PW_Hours__c) hours,
                COUNT(Id) total
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds AND (PW_Status__c = 'Completed' OR PW_Hours_Status__c = 'Approved')
            WITH USER_MODE
            GROUP BY PW_Contact__c, PW_Status__c, PW_Hours_Status__c
            LIMIT :MAX_ROWS
        ]) {
            Decimal hours = row.get('hoursStatus') == 'Approved' ? (Decimal) row.get('hours') : 0;
            Integer completed = row.get('status') == 'Completed' ? (Integer) row.get('total') : 0;
            totals.get((Id) row.get('person')).add(hours, completed);
        }
        return totals;
    }

    /**
     * One person's approved hours and completed shifts.
     */
    public inherited sharing class Totals {
        /** Approved hours from time entries and shifts. */
        public Decimal hours = 0;
        /** Completed shifts. */
        public Integer shifts = 0;

        /**
         * Adds hours and shifts.
         * @param moreHours hours to add; null adds none
         * @param moreShifts shifts to add
         */
        public void add(Decimal moreHours, Integer moreShifts) {
            hours += moreHours == null ? 0 : moreHours;
            shifts += moreShifts;
        }
    }
}
