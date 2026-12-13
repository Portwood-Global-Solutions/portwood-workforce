/**
 * The nightly hours rollup, at 01:00: brings every volunteer's totals up to date through
 * Hours.recalculateTotals, 200 people per batch. Hours This Year starts again each January 1, so
 * everyone with a Volunteer Status or hours already rolled up is recalculated each night.
 *
 * Why without sharing: a scheduled job runs as the user who scheduled it, and the rollup must read
 * every volunteer whoever that user can see. It reads only Contact Ids here; the reads and writes
 * of hours go through PW_HoursEntrySystem.
 */
public without sharing class PW_HoursRollupJob implements Database.Batchable<SObject>, Database.Stateful, Schedulable, PW_JobCatalog.ScheduledJob {
    private static final Integer BATCH_SIZE = 200;
    private Integer failedBatches = 0;

    /**
     * Makes the job, for the job catalog and the scheduler.
     */
    public PW_HoursRollupJob() {
        this.failedBatches = 0;
    }

    /**
     * Runs nightly at 01:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 1 * * ?';
    }

    /**
     * Starts the batch when the schedule fires.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_HoursRollupJob(), BATCH_SIZE);
    }

    /**
     * Finds the people to recalculate.
     * @param context the batch
     * @return volunteers and anyone with hours rolled up
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM Contact
                WHERE PW_Volunteer_Status__c != NULL OR PW_Lifetime_Hours__c != NULL
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Recalculates one batch of people.
     * @param context the batch
     * @param scope the people
     */
    public void execute(Database.BatchableContext context, List<Contact> scope) {
        try {
            PW_HoursServices.entry().recalculateTotals(new List<Id>(new Map<Id, Contact>(scope).keySet()));
        } catch (Exception error) {
            failedBatches++;
            PW_ErrorLog.log('PW_HoursRollupJob', error);
        }
    }

    /**
     * Notes how many batches failed, if any.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        if (failedBatches > 0) {
            PW_ErrorLog.log('PW_HoursRollupJob', failedBatches + ' batches failed', PW_ErrorLog.SEVERITY_WARNING);
        }
    }
}
