/**
 * Nightly at 2:00: marks waiver signatures past their last day Expired and emails PW_Waiver_Expiring
 * to people whose signature ends Expiry Reminder (Days Before) from today. Runs in batches of 200
 * through Waiver.expireAcceptances' rules (PW_WaiverSigningSystem.expire).
 *
 * Why system mode and without sharing: this is a system job. Signatures belong to many people and
 * owners, and every lapsed one must expire no matter who owns it, so eligibility stops counting it.
 */
public without sharing class PW_WaiverExpiryJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    /** Records in each batch. */
    public static final Integer BATCH_SIZE = 200;

    private final Date asOf;

    /**
     * Builds the job, as of today.
     */
    public PW_WaiverExpiryJob() {
        this(Date.today());
    }

    @TestVisible
    private PW_WaiverExpiryJob(Date asOf) {
        this.asOf = asOf;
    }

    /**
     * Runs every night at 2:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 2 * * ?';
    }

    /**
     * Starts the batch.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_WaiverExpiryJob(Date.today()), BATCH_SIZE);
    }

    /**
     * Finds the Valid signatures that lapsed or end soon.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Date remindOn = asOf.addDays(PW_WaiverSigningSystem.reminderDays());
        return Database.getQueryLocator(
            [
                SELECT Id, PW_Contact__c, PW_Expires_On__c, PW_Waiver_Template__r.Name
                FROM PW_Waiver_Acceptance__c
                WHERE PW_Status__c = 'Valid' AND (PW_Expires_On__c < :asOf OR PW_Expires_On__c = :remindOn)
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Expires one chunk and emails its reminders.
     * @param context the batch context
     * @param scope the due signatures
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        PW_WaiverSigningSystem.expire((List<PW_Waiver_Acceptance__c>) scope, asOf);
    }

    /**
     * Nothing follows the batch.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        return;
    }
}
