/**
 * Nightly clean-up of sign-in records: login challenges a day after they expire, portal sessions
 * 90 days after they expire or are revoked, and rate-limit buckets idle for a day. Runs as three
 * chained batches, one per object. The catalog schedules it through PW_ScheduledWork (A50), so it is
 * not Schedulable itself.
 *
 * Why system mode and without sharing: this is a system job. Challenges and buckets are created by
 * the portal guest user and sessions belong to volunteers, so no single user can see them all, and
 * expired sign-in records must be removed no matter who owns them.
 */
public without sharing class PW_IdentityCleanupJob implements PW_ScheduledJob, Database.Batchable<SObject> {
    /** Days a session is kept after it expires or is revoked. */
    public static final Integer SESSION_RETENTION_DAYS = 90;
    private static final Integer BATCH_SIZE = 2000;
    private static final Integer STAGE_CHALLENGES = 0;
    private static final Integer STAGE_SESSIONS = 1;
    private static final Integer STAGE_BUCKETS = 2;

    private final Integer stage;

    /**
     * Builds the job at its first stage.
     */
    public PW_IdentityCleanupJob() {
        this(STAGE_CHALLENGES);
    }

    @TestVisible
    private PW_IdentityCleanupJob(Integer stage) {
        this.stage = stage;
    }

    /**
     * Runs every night at 3:15.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 15 3 * * ?';
    }

    /**
     * Starts the first batch. PW_ScheduledWork calls this on the job's schedule.
     */
    public void start() {
        Database.executeBatch(new PW_IdentityCleanupJob(STAGE_CHALLENGES), BATCH_SIZE);
    }

    /**
     * Finds the records this stage removes.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Datetime dayAgo = Datetime.now().addDays(-1);
        Datetime retention = Datetime.now().addDays(-SESSION_RETENTION_DAYS);
        if (stage == STAGE_CHALLENGES) {
            return Database.getQueryLocator(
                [SELECT Id FROM PW_Login_Challenge__c WHERE PW_Expires_At__c < :dayAgo WITH SYSTEM_MODE]
            );
        }
        if (stage == STAGE_SESSIONS) {
            return Database.getQueryLocator(
                [
                    SELECT Id
                    FROM PW_Portal_Session__c
                    WHERE PW_Expires_At__c < :retention OR (PW_Revoked__c = TRUE AND LastModifiedDate < :retention)
                    WITH SYSTEM_MODE
                ]
            );
        }
        return Database.getQueryLocator(
            [SELECT Id FROM PW_Rate_Limit_Bucket__c WHERE PW_Window_Start__c < :dayAgo WITH SYSTEM_MODE]
        );
    }

    /**
     * Deletes one chunk. Rows that cannot be deleted are left for the next night.
     * @param context the batch context
     * @param scope the records to delete
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        Database.delete(scope, false, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Starts the next stage.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        if (stage < STAGE_BUCKETS) {
            Database.executeBatch(new PW_IdentityCleanupJob(stage + 1), BATCH_SIZE);
        }
    }
}
