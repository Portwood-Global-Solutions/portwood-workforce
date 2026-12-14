/**
 * The nightly group hours roll-up, at 02:00, an hour after the Contact hours roll-up
 * (PW_HoursRollupJob, 01:00): brings every active group's Hours This Year up to date through
 * Groups.recalculateGroupHours, 200 groups per batch.
 *
 * Why without sharing: Hours This Year is a system-managed field. A scheduled job runs as the user who
 * scheduled it, and the roll-up must reach every active group whoever that user can see. It reads
 * only group Ids here; the reads and writes of hours go through PW_GroupsRollupSystem.
 */
public without sharing class PW_GroupHoursRollupJob implements Database.Batchable<SObject>, Database.Stateful, Schedulable, PW_JobCatalog.ScheduledJob {
    /** The groups one batch adds up. */
    public static final Integer GROUPS_PER_BATCH = 200;
    private static final String JOB_SOURCE = 'PW_GroupHoursRollupJob';
    private Integer failedBatches;

    /**
     * Makes the job, for the job catalog and the scheduler.
     */
    public PW_GroupHoursRollupJob() {
        this.failedBatches = 0;
    }

    /**
     * Runs nightly at 02:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 2 * * ?';
    }

    /**
     * Starts the batch when the schedule fires.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_GroupHoursRollupJob(), GROUPS_PER_BATCH);
    }

    /**
     * Finds the active groups.
     * @param context the batch
     * @return every active group
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator(
            [SELECT Id FROM PW_Volunteer_Group__c WHERE PW_Active__c = TRUE WITH SYSTEM_MODE]
        );
    }

    /**
     * Adds up one batch of groups.
     * @param context the batch
     * @param scope the groups
     */
    public void execute(Database.BatchableContext context, List<PW_Volunteer_Group__c> scope) {
        try {
            PW_GroupsServices.rollup()
                .recalculateGroupHours(new List<Id>(new Map<Id, PW_Volunteer_Group__c>(scope).keySet()));
        } catch (Exception error) {
            failedBatches++;
            PW_ErrorLog.log(JOB_SOURCE, error);
        }
    }

    /**
     * Notes how many batches failed, if any.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        if (failedBatches > 0) {
            PW_ErrorLog.log(JOB_SOURCE, failedBatches + ' batches failed', PW_ErrorLog.SEVERITY_WARNING);
        }
    }
}
