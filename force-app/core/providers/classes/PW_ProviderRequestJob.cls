/**
 * Hourly: wakes every Outgoing Provider Request still unsent 15 minutes after it was saved, so its
 * change event fires again and the outbox's change-event trigger sends it (A33). It never
 * publishes, so whoever schedules it needs no Create on the Provider Request event. It runs as that
 * user; the requests are touched in PW_ProviderSlotsRequestsSystem. It keeps trying every hour until
 * a request is sent, so requests saved before Change Data Capture is on go out once it is (A34);
 * the fifth attempt is logged once.
 */
public with sharing class PW_ProviderRequestJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /** Minutes a request waits for its change event before the job wakes it. */
    public static final Integer WAIT_MINUTES = 15;

    /**
     * Runs every hour, at 20 minutes past.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 20 * * * ?';
    }

    /**
     * Wakes the requests still unsent.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        PW_ProviderSlotsServices.requests().retryProviderRequests(WAIT_MINUTES);
    }
}
