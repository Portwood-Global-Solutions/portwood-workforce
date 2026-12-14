/**
 * Implemented by every scheduled Portwood job (A50, docs/build/job-catalog.md). PW_ScheduledWork
 * is the only Schedulable class: it finds a job by its class name and calls start(), so a
 * scheduled job holds no Portwood code but PW_ScheduledWork and this interface.
 *
 * This interface never changes after the first release: an upgrade that changed it would fail in
 * every org that has a Portwood job scheduled. A new need gets a new interface.
 */
public interface PW_ScheduledJob {
    /**
     * When the job runs, as a Salesforce cron expression, for example `0 15 3 * * ?`.
     * @return the cron expression
     */
    String cronExpression();

    /**
     * Starts one run: starts a batch, enqueues a queueable, or does the work.
     */
    void start();
}
