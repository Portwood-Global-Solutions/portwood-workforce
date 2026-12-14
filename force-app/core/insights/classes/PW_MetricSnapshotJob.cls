/**
 * The nightly Metric Snapshot job: at 03:30 it takes yesterday's snapshots through
 * Insights.takeSnapshots. An admin's rebuild runs it over a range of past days, a week of days per
 * batch.
 *
 * Why without sharing and system mode: snapshots are org-wide counts with no names in them, so the
 * counts of people must include every Contact, not only those the scheduling user can see, and the
 * Snapshot Key is a system-managed field no permission set may edit. Only the counts below and the
 * snapshot save run in system mode; PW_InsightsSnapshotsService checks first that the running user
 * may create and edit Metric Snapshots (Portwood Admin).
 */
public without sharing class PW_MetricSnapshotJob implements Schedulable, Database.Batchable<Date>, PW_JobCatalog.ScheduledJob {
    /** Days each batch takes. */
    public static final Integer DAYS_PER_BATCH = 7;

    private final Date firstDay;
    private final Date lastDay;

    /**
     * Builds the nightly job, which takes yesterday.
     */
    public PW_MetricSnapshotJob() {
        this(Date.today().addDays(-1), Date.today().addDays(-1));
    }

    /**
     * Builds a job that takes every day in a range.
     * @param firstDay the first day
     * @param lastDay the last day
     */
    public PW_MetricSnapshotJob(Date firstDay, Date lastDay) {
        this.firstDay = firstDay;
        this.lastDay = lastDay;
    }

    /**
     * Runs every night at 3:30.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 3 * * ?';
    }

    /**
     * Starts the batch for yesterday.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_MetricSnapshotJob(), DAYS_PER_BATCH);
    }

    /**
     * Lists the days to take.
     * @param context the batch context
     * @return every day from the first to the last
     */
    public Iterable<Date> start(Database.BatchableContext context) {
        List<Date> days = new List<Date>();
        for (Date day = firstDay; day <= lastDay; day = day.addDays(1)) {
            days.add(day);
        }
        return days;
    }

    /**
     * Takes the snapshots of each day in the batch.
     * @param context the batch context
     * @param days the days
     */
    public void execute(Database.BatchableContext context, List<Date> days) {
        PW_IInsightsSnapshotsService service = PW_InsightsServices.snapshots();
        for (Date day : days) {
            service.takeSnapshots(day);
        }
    }

    /**
     * Nothing to do after the last batch.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        return;
    }

    /**
     * Saves snapshot rows, inserting new keys and updating saved ones.
     * @param rows the snapshots, with Id set on rows already saved
     */
    public static void saveSnapshots(List<PW_Metric_Snapshot__c> rows) {
        Database.upsert(rows, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Counts people whose last shift fell in a window, per chapter and day.
     * @param fromLastShift the first last-shift day
     * @param toLastShift the last last-shift day
     * @return rows of chapter, lastShift, and people
     */
    public static List<AggregateResult> countByLastShift(Date fromLastShift, Date toLastShift) {
        return [
            SELECT PW_Chapter__c chapter, PW_Last_Shift_Date__c lastShift, COUNT(Id) people
            FROM Contact
            WHERE PW_Last_Shift_Date__c >= :fromLastShift AND PW_Last_Shift_Date__c <= :toLastShift
            WITH SYSTEM_MODE
            GROUP BY PW_Chapter__c, PW_Last_Shift_Date__c
        ];
    }

    /**
     * Counts people who first served on or before a day and served since another, per chapter.
     * @param firstServedBy the latest first-service day
     * @param servedAfter only people whose last shift is after this day; null for anyone who served
     * @return rows of chapter and people
     */
    public static List<AggregateResult> countServed(Date firstServedBy, Date servedAfter) {
        Date after = servedAfter == null ? Date.newInstance(1900, 1, 1) : servedAfter;
        return [
            SELECT PW_Chapter__c chapter, COUNT(Id) people
            FROM Contact
            WHERE PW_First_Service_Date__c <= :firstServedBy AND PW_Last_Shift_Date__c > :after
            WITH SYSTEM_MODE
            GROUP BY PW_Chapter__c
        ];
    }
}
