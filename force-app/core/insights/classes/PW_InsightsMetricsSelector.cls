/**
 * Staff reads of Metric Snapshots for the Insights page, in user mode. The query is one of three
 * fixed texts, picked by the filters it is given; every value goes in a bind.
 */
public inherited sharing class PW_InsightsMetricsSelector {
    /** The most snapshot rows one read adds up (the getInsights row budget). */
    public static final Integer MAX_ROWS = 40000;
    private static final String SELECT_TOTALS =
        'SELECT PW_Metric__c metric, PW_Period_Start__c periodStart, SUM(PW_Value__c) total, COUNT(Id) rowCount' +
        ' FROM PW_Metric_Snapshot__c' +
        ' WHERE PW_Period_Type__c = :periodType AND PW_Period_Start__c >= :fromDate AND PW_Period_Start__c <= :toDate' +
        ' AND PW_Metric__c IN :metrics';
    private static final String GROUP_BY = ' GROUP BY PW_Period_Start__c, PW_Metric__c ORDER BY PW_Period_Start__c ASC, PW_Metric__c ASC';
    private static final String PROGRAMS = ' AND PW_Program__c IN :programIds';
    private static final String PROGRAMS_IN_CHAPTER = ' AND PW_Program__c IN :programIds AND PW_Chapter__c = :chapterId';
    private static final String CHAPTER_OR_ORGANIZATION = ' AND PW_Program__c = NULL AND PW_Chapter__c = :chapterId';
    // A Monday, so weeks start on Monday whatever the user's locale.
    private static final Date FIRST_MONDAY = Date.newInstance(1900, 1, 1);

    /**
     * Adds up snapshot values per metric and period start. With programs, the rows for those
     * programs (and the chapter, when one is given); with only a chapter, that chapter's
     * all-program rows; with neither, the whole-organization rows.
     * @param filter the period type, dates, metrics, programs, and chapter
     * @return rows with `metric`, `periodStart`, `total`, and `rowCount`, oldest period first
     * @throws PW_Exception.NotAuthorizedException when the user cannot read Metric Snapshots
     */
    public List<AggregateResult> selectTotals(SnapshotFilter filter) {
        if (!Schema.SObjectType.PW_Metric_Snapshot__c.isAccessible()) {
            throw PW_Exception.notAuthorized('The user cannot read Metric Snapshots');
        }
        String scope = filter.chapterId == null ? PROGRAMS : PROGRAMS_IN_CHAPTER;
        if (filter.programIds.isEmpty()) {
            scope = CHAPTER_OR_ORGANIZATION;
        }
        Map<String, Object> binds = new Map<String, Object>{
            'periodType' => filter.periodType,
            'fromDate' => filter.fromDate,
            'toDate' => filter.toDate,
            'metrics' => filter.metrics,
            'programIds' => filter.programIds,
            'chapterId' => filter.chapterId
        };
        return Database.queryWithBinds(
            SELECT_TOTALS + scope + GROUP_BY + ' LIMIT ' + MAX_ROWS,
            binds,
            AccessLevel.USER_MODE
        );
    }

    /**
     * The start of the period that holds a day: the day itself, its week's Monday, or the 1st of
     * its month.
     * @param periodType Day, Week, or Month
     * @param day the day
     * @return the period start
     */
    public static Date periodStart(String periodType, Date day) {
        if (periodType == 'Month') {
            return day.toStartOfMonth();
        }
        return periodType == 'Week' ? day.addDays(-Math.mod(FIRST_MONDAY.daysBetween(day), 7)) : day;
    }

    /**
     * What to read: built by the Metrics service from a checked query.
     */
    public inherited sharing class SnapshotFilter {
        /** Day, Week, or Month. */
        public String periodType;
        /** The first period start to read. */
        public Date fromDate;
        /** The last period start to read. */
        public Date toDate;
        /** Metric picklist values. */
        public Set<String> metrics = new Set<String>();
        /** Programs, or empty for all programs. */
        public Set<Id> programIds = new Set<Id>();
        /** A chapter, or null. */
        public Id chapterId;
    }
}
