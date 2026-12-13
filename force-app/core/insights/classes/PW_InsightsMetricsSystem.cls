/**
 * Reads for the lead team summary in the volunteer portal.
 *
 * Why system mode and without sharing: a shift lead signs in to the portal by magic link and has no
 * Salesforce user, so the request runs as the site guest user, who holds no object permissions and
 * no sharing by design. Only PW_InsightsMetricsService calls this class, after
 * PW_IdentityResolver has resolved a session with the lead scope. Every query here is filtered to
 * shifts whose Lead Volunteer is that resolved Contact, and only counts and totals leave this
 * class, never records.
 */
public without sharing class PW_InsightsMetricsSystem {
    private static final String CANCELLED = 'Cancelled';
    private static final String COMPLETED = 'Completed';
    private static final String NO_SHOW = 'No Show';
    private static final Set<String> FILLED_STATUSES = new Set<String>{ 'Confirmed', 'Checked In', COMPLETED, NO_SHOW };

    /**
     * Sums up the shifts a Contact leads in a time window: how many, how full, the hours worked,
     * and the no-shows. Cancelled shifts are left out.
     * @param leadContactId the resolved lead's Contact
     * @param startsFrom the first moment of the window
     * @param startsBefore the moment after the window
     * @return the summary
     */
    public static PW_TeamSummaryDto ledTeamSummary(Id leadContactId, Datetime startsFrom, Datetime startsBefore) {
        AggregateResult shifts = [
            SELECT COUNT(Id) shifts, SUM(PW_Capacity__c) places
            FROM PW_Shift__c
            WHERE
                PW_Lead_Contact__c = :leadContactId
                AND PW_Start__c >= :startsFrom
                AND PW_Start__c < :startsBefore
                AND PW_Status__c != :CANCELLED
            WITH SYSTEM_MODE
        ];
        Map<String, Decimal> people = new Map<String, Decimal>();
        Map<String, Decimal> hours = new Map<String, Decimal>();
        for (AggregateResult row : [
            SELECT PW_Status__c status, COUNT(Id) people, SUM(PW_Hours__c) hours
            FROM PW_Assignment__c
            WHERE
                PW_Shift__r.PW_Lead_Contact__c = :leadContactId
                AND PW_Shift__r.PW_Start__c >= :startsFrom
                AND PW_Shift__r.PW_Start__c < :startsBefore
                AND PW_Shift__r.PW_Status__c != :CANCELLED
            WITH SYSTEM_MODE
            GROUP BY PW_Status__c
        ]) {
            people.put((String) row.get('status'), (Integer) row.get('people'));
            hours.put((String) row.get('status'), (Decimal) row.get('hours'));
        }
        Decimal filled = 0;
        for (String status : FILLED_STATUSES) {
            filled += valueOf(people, status);
        }
        Decimal places = valueOf(new Map<String, Decimal>{ 'places' => (Decimal) shifts.get('places') }, 'places');
        PW_TeamSummaryDto summary = new PW_TeamSummaryDto();
        summary.shiftsLed = (Integer) shifts.get('shifts');
        summary.fillRate = places > 0 ? (filled / places).setScale(2) : 0;
        summary.hoursThisMonth = valueOf(hours, COMPLETED);
        summary.noShowsThisMonth = valueOf(people, NO_SHOW).intValue();
        return summary;
    }

    private static Decimal valueOf(Map<String, Decimal> values, String key) {
        Decimal value = values.get(key);
        return value == null ? 0 : value;
    }
}
