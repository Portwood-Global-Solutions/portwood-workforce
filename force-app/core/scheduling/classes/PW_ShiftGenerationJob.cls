/**
 * The ShiftGeneration nightly job (00:30): extends every active shift pattern so it always has
 * shifts the set number of weeks ahead, 50 patterns per batch, through
 * PW_IShiftGenerationPatternsService.generateShifts. It also records how far each pattern has made
 * shifts, for that service.
 *
 * Why system mode and without sharing: this is a system job. It must find every active pattern,
 * whoever owns it, so its start query runs in system mode; generating runs through the service, in
 * the mode of the user who scheduled the job. Shifts Made Through
 * (PW_Shift_Pattern__c.PW_Generated_Through__c) is set only by Portwood code, so every permission
 * set grants it read-only and a user-mode save cannot write it. markGenerated writes that one field,
 * and nothing else, on patterns its callers have just saved in user mode or selected themselves. It
 * never takes an Id from a request.
 */
public without sharing class PW_ShiftGenerationJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    /** Patterns per batch. */
    public static final Integer BATCH_SIZE = 50;
    private static final String CRON_NIGHTLY = '0 30 0 * * ?';
    private static final String SOURCE = 'PW_ShiftGenerationJob';

    /**
     * Records the last date each pattern has made shifts for.
     * @param madeThrough the last date, by pattern Id; the patterns were just saved or selected
     */
    public static void markGenerated(Map<Id, Date> madeThrough) {
        List<PW_Shift_Pattern__c> patterns = new List<PW_Shift_Pattern__c>();
        for (Id patternId : madeThrough.keySet()) {
            patterns.add(new PW_Shift_Pattern__c(Id = patternId, PW_Generated_Through__c = madeThrough.get(patternId)));
        }
        if (!patterns.isEmpty()) {
            Database.update(patterns, true, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * When the job runs: nightly at 00:30.
     * @return the cron expression
     */
    public String cronExpression() {
        return CRON_NIGHTLY;
    }

    /**
     * Starts the nightly batch.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_ShiftGenerationJob(), BATCH_SIZE);
    }

    /**
     * Finds the active patterns that have not ended.
     * @param context the batch
     * @return the patterns
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Date yesterday = Date.today().addDays(-1);
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM PW_Shift_Pattern__c
                WHERE PW_Active__c = TRUE AND (PW_Ends_On__c = NULL OR PW_Ends_On__c >= :yesterday)
                WITH SYSTEM_MODE
                ORDER BY Id
            ]
        );
    }

    /**
     * Extends one batch of patterns.
     * @param context the batch
     * @param scope the patterns
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        PW_ShiftGenerationServices.patterns().generateShifts(new List<Id>(new Map<Id, SObject>(scope).keySet()));
    }

    /**
     * Logs a batch that failed, so an admin sees it in the error log.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        logFailures(
            [
                SELECT NumberOfErrors, ExtendedStatus
                FROM AsyncApexJob
                WHERE Id = :context.getJobId() AND NumberOfErrors > 0
                WITH SYSTEM_MODE
            ]
        );
    }

    @TestVisible
    private static void logFailures(List<AsyncApexJob> failed) {
        for (AsyncApexJob job : failed) {
            PW_ErrorLog.log(
                SOURCE,
                job.NumberOfErrors + ' batches failed: ' + job.ExtendedStatus,
                PW_ErrorLog.SEVERITY_ERROR
            );
        }
    }
}
