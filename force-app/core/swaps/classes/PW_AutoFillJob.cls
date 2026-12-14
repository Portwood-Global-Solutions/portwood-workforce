/**
 * Nightly at 18:00, offers open shifts that start inside Auto-Fill Window (Hours) to the best-fit
 * volunteers (Swaps.runAutoFill, template PW_Open_Shift_Offer), in batches of up to 50 shifts
 * (A31). Each batch scores its shifts with one Matching.scoreForShifts call and sends its emails
 * with one Messaging.sendTemplated call. Does nothing while Nightly Auto-Fill On is off.
 *
 * Why without sharing: a scheduled job runs as whoever scheduled it, and every open shift in the
 * window must be offered whatever that user can see. The job only reads open shifts, their
 * bookings, earlier offers, and Active volunteers, and saves nothing but the logged emails;
 * nothing goes back to a client.
 */
public without sharing class PW_AutoFillJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    private static final String OPEN_SHIFT_IDS_SOQL =
        'SELECT Id FROM PW_Shift__c WHERE PW_Status__c = :open AND (PW_Open_Spots__c > 0 OR PW_Open_Spots__c = NULL) ' +
        'AND PW_Start__c > :startsAfter AND PW_Start__c <= :startsBy ORDER BY PW_Start__c, Id';

    /**
     * Runs every day at 18:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 18 * * ?';
    }

    /**
     * Starts the batch while Nightly Auto-Fill is on.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        if (PW_SwapsCoverageSettings.autoFillOn()) {
            Database.executeBatch(new PW_AutoFillJob(), PW_SwapsCoverageSettings.batchSize());
        }
    }

    /**
     * The open shifts inside the window.
     * @param context the batch context
     * @return a locator over their Ids
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Datetime now = Datetime.now();
        return Database.getQueryLocatorWithBinds(
            OPEN_SHIFT_IDS_SOQL,
            new Map<String, Object>{
                'open' => 'Open',
                'startsAfter' => now,
                'startsBy' => now.addHours(PW_SwapsCoverageSettings.autoFillHours())
            },
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Offers one batch of shifts. Each shift is read again, so one that filled since the batch
     * started is skipped; nothing is offered if Nightly Auto-Fill was turned off meanwhile.
     * @param context the batch context
     * @param scope the shifts, Id only
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        if (!PW_SwapsCoverageSettings.autoFillOn()) {
            return;
        }
        Datetime now = Datetime.now();
        Set<Id> ids = new Map<Id, SObject>(scope).keySet();
        PW_SwapsCoverageSystem store = new PW_SwapsCoverageSystem();
        List<PW_Shift__c> shifts = store.selectOpenShifts(
            new List<Datetime>{ now, now.addHours(PW_SwapsCoverageSettings.autoFillHours()) },
            ids,
            ids.size()
        );
        PW_SwapsCoverageWaves.offer(store, shifts);
    }

    /**
     * Logs a warning when any batch failed, so a lost wave or offer shows in the error log.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        PW_SwapsCoverageSettings.logFailedBatches('PW_AutoFillJob', context.getJobId());
    }
}
