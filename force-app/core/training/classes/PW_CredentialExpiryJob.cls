/**
 * Nightly at 2:30: expires lapsed credentials and course enrollments, and sends the expired and
 * expiring-soon emails. Runs as two chained batches of 200: credentials, then enrollments.
 *
 * Why system mode and without sharing: this is a system job. Credentials and enrollments belong to
 * many people and owners, and every lapsed one must expire no matter who owns it, so eligibility
 * stops counting it.
 */
public without sharing class PW_CredentialExpiryJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    /** Records in each batch. */
    public static final Integer BATCH_SIZE = 200;
    private static final Integer STAGE_CREDENTIALS = 0;
    private static final Integer STAGE_ENROLLMENTS = 1;

    private final Integer stage;
    private final Date asOf;

    /**
     * Builds the job at its first stage, as of today.
     */
    public PW_CredentialExpiryJob() {
        this(STAGE_CREDENTIALS, Date.today());
    }

    @TestVisible
    private PW_CredentialExpiryJob(Integer stage, Date asOf) {
        this.stage = stage;
        this.asOf = asOf;
    }

    /**
     * Runs every night at 2:30.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 2 * * ?';
    }

    /**
     * Starts the first batch.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_CredentialExpiryJob(STAGE_CREDENTIALS, Date.today()), BATCH_SIZE);
    }

    /**
     * Finds the records this stage works on.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        if (stage == STAGE_CREDENTIALS) {
            Date remindOn = asOf.addDays(PW_TrainingCredentialsSystem.reminderDays());
            return Database.getQueryLocator(
                [
                    SELECT Id, PW_Contact__c, PW_Qualification_Type__c, PW_Qualification_Name__c, PW_Expires_On__c
                    FROM PW_Qualification__c
                    WHERE PW_Status__c = 'Valid' AND (PW_Expires_On__c < :asOf OR PW_Expires_On__c = :remindOn)
                    WITH SYSTEM_MODE
                ]
            );
        }
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM PW_Course_Enrollment__c
                WHERE PW_Status__c = 'Passed' AND PW_Expires_On__c < :asOf
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Expires one chunk and queues its emails.
     * @param context the batch context
     * @param scope the credentials or enrollments of this stage
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        List<PW_Qualification__c> credentials = new List<PW_Qualification__c>();
        List<PW_Course_Enrollment__c> enrollments = new List<PW_Course_Enrollment__c>();
        if (stage == STAGE_CREDENTIALS) {
            credentials.addAll((List<PW_Qualification__c>) scope);
        } else {
            enrollments.addAll((List<PW_Course_Enrollment__c>) scope);
        }
        PW_TrainingCredentialsSystem.expire(credentials, enrollments, asOf);
    }

    /**
     * Starts the enrollment stage after the credential stage.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        if (stage == STAGE_CREDENTIALS && !Test.isRunningTest()) {
            Database.executeBatch(new PW_CredentialExpiryJob(STAGE_ENROLLMENTS, asOf), BATCH_SIZE);
        }
    }
}
