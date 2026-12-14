/**
 * Sends the next wave of every open coverage request whose wait has passed, every 30 minutes, in
 * batches of up to 50 requests (Swaps.sendCoverageWaves, A31). Each batch scores its shifts with
 * one Matching.scoreForShifts call and sends its emails with one Messaging.sendTemplated call.
 *
 * Salesforce cron runs a job at most once an hour, so the catalog schedule runs at the top of each
 * hour and that run schedules one more batch 30 minutes later.
 *
 * Why without sharing: a scheduled job runs as whoever scheduled it, and every open request must
 * get its wave whatever that user can see. The job only reads open coverage requests, their shifts,
 * bookings, earlier cover emails, and Active volunteers, and saves only Waves Sent, Last Wave At,
 * Status, and Filled By, all of them system-managed fields; nothing goes back to a client.
 */
public without sharing class PW_CoverageWaveJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    /** The name of the extra run 30 minutes after each hourly run. */
    @TestVisible
    private static final String HALF_HOUR_NAME = PW_JobCatalog.NAME_PREFIX + 'Coverage Waves (half past)';
    private static final Integer HALF_HOUR = 30;
    private static final String DUE_IDS_SOQL =
        'SELECT Id FROM PW_Coverage_Request__c WHERE PW_Status__c = :open ' +
        'AND (PW_Last_Wave_At__c = NULL OR PW_Last_Wave_At__c <= :cutoff) ORDER BY PW_Shift__r.PW_Start__c, Id';

    /**
     * Runs at the top of every hour; each run adds one more 30 minutes later.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 * * * ?';
    }

    /**
     * Starts the batch now, and once more in 30 minutes.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_CoverageWaveJob(), PW_SwapsCoverageSettings.batchSize());
        List<CronTrigger> pending = [
            SELECT Id
            FROM CronTrigger
            WHERE CronJobDetail.Name = :HALF_HOUR_NAME
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (pending.isEmpty()) {
            System.scheduleBatch(
                new PW_CoverageWaveJob(),
                HALF_HOUR_NAME,
                HALF_HOUR,
                PW_SwapsCoverageSettings.batchSize()
            );
        }
    }

    /**
     * The requests that are due now.
     * @param context the batch context
     * @return a locator over their Ids
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocatorWithBinds(
            DUE_IDS_SOQL,
            new Map<String, Object>{ 'open' => 'Open', 'cutoff' => cutoff(Datetime.now()) },
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Sends one batch of waves. Each request is read again, so one that filled or was answered
     * since the batch started is judged as it is now.
     * @param context the batch context
     * @param scope the requests, Id only
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        Datetime asOf = Datetime.now();
        Set<Id> ids = new Map<Id, SObject>(scope).keySet();
        PW_SwapsCoverageSystem store = new PW_SwapsCoverageSystem();
        PW_SwapsCoverageWaves.sendWaves(store, store.selectDueRequests(cutoff(asOf), ids, ids.size()), asOf);
    }

    /**
     * Logs a warning when any batch failed, so a lost wave or offer shows in the error log.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        PW_SwapsCoverageSettings.logFailedBatches('PW_CoverageWaveJob', context.getJobId());
    }

    private static Datetime cutoff(Datetime asOf) {
        return asOf.addMinutes(-PW_SwapsCoverageSettings.waitMinutes());
    }
}
