/**
 * Hourly: sends any Outgoing Provider Request still unsent 15 minutes after it was saved, in case
 * the packaged flow PW_Provider_Request_Publish missed it (A32, RT-21). Sends through
 * `ProviderSlots.publishProviderRequests`, 200 at a time, so a request is never sent twice.
 *
 * It runs as the user who scheduled it. When that user cannot publish the Provider Request event
 * (no permission set grants Create on it), it sends nothing, logs one PW_ErrorLog entry for the
 * run, and leaves the requests for the flow.
 *
 * Why system mode and without sharing: this is a system job. Requests are saved by Portwood code
 * for many people, including portal guests, and no permission set may read them all.
 */
public without sharing class PW_ProviderRequestJob implements Schedulable, Database.Batchable<SObject>, Database.Stateful, PW_JobCatalog.ScheduledJob {
    /** Minutes a request waits for the flow before the job sends it. */
    public static final Integer WAIT_MINUTES = 15;
    private static final Integer BATCH_SIZE = 200;
    private static final String LOG_SOURCE = 'PW_ProviderRequestJob';
    private Integer leftCount = 0;

    /**
     * Runs every hour, at 20 minutes past.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 20 * * * ?';
    }

    /**
     * Starts the batch.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_ProviderRequestJob(), BATCH_SIZE);
    }

    /**
     * Finds the requests still unsent after the wait.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return new PW_ProviderSlotsRequestsSelector().unsentSavedBefore(Datetime.now().addMinutes(-WAIT_MINUTES));
    }

    /**
     * Sends one chunk, unless the running user cannot publish.
     * @param context the batch context
     * @param scope the requests
     */
    public void execute(Database.BatchableContext context, List<PW_Provider_Outbox__c> scope) {
        List<Id> requestIds = new List<Id>(new Map<Id, PW_Provider_Outbox__c>(scope).keySet());
        if (!canPublish()) {
            leftCount += requestIds.size();
            return;
        }
        PW_ProviderSlotsServices.requests().publishProviderRequests(requestIds);
    }

    /**
     * Logs one entry when the running user could not publish.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        if (leftCount > 0) {
            PW_ErrorLog.log(
                LOG_SOURCE,
                leftCount +
                ' provider requests were left for the flow: the user who scheduled this job cannot publish them.',
                PW_ErrorLog.SEVERITY_WARNING
            );
        }
    }

    @TestVisible
    private static Boolean canPublish() {
        return Schema.SObjectType.PW_Provider_Request__e.isCreateable();
    }
}
