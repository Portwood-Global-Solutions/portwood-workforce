/**
 * Every night at 03:00, gives volunteers the milestones and badges they have newly earned, such as
 * anniversaries (Recognition.evaluateAwards), 200 people per batch. Runs in user mode as the admin
 * who scheduled it.
 */
public inherited sharing class PW_RecognitionJob implements Schedulable, PW_JobCatalog.ScheduledJob, Database.Batchable<SObject> {
    private static final Integer BATCH_SIZE = 200;

    /**
     * Runs every night at 03:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 3 * * ?';
    }

    /**
     * Starts the batch.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_RecognitionJob(), BATCH_SIZE);
    }

    /**
     * Every volunteer with a Volunteer Since date.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator(
            [SELECT Id FROM Contact WHERE PW_Volunteer_Since__c != NULL WITH USER_MODE ORDER BY Id]
        );
    }

    /**
     * Runs one award pass over a batch of volunteers.
     * @param context the batch context
     * @param scope the volunteers
     */
    public void execute(Database.BatchableContext context, List<Contact> scope) {
        List<Id> contactIds = new List<Id>();
        for (Contact person : scope) {
            contactIds.add(person.Id);
        }
        PW_RecognitionServices.awards().evaluateAwards(contactIds);
    }

    /**
     * Nothing to do when the last batch ends.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        return;
    }
}
