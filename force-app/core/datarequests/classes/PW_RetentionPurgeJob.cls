/**
 * Nightly at 05:00, runs the retention purge (DataRequests.runRetentionPurge). Each pass removes up
 * to 200 of each kind of record; while a kind still fills a page, another pass is queued. Runs in
 * user mode as the admin who scheduled it, so it removes only what that admin may delete.
 */
public inherited sharing class PW_RetentionPurgeJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /**
     * Runs every night at 05:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 5 * * ?';
    }

    /**
     * Queues the first pass.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Pass());
    }

    /**
     * Purges one page of each kind.
     * @return true when any kind filled its page, so more may be left
     */
    @TestVisible
    private static Boolean purgeOnePage() {
        PW_RetentionRunResultDto result = PW_DataRequestsServices.care().runRetentionPurge(Date.today());
        Integer fullest = Math.max(
            Math.max(result.applicationsPurged, result.messagesPurged),
            Math.max(result.registrationsPurged, result.errorLogsPurged)
        );
        return fullest >= PW_DataRequestsCareSelector.PAGE;
    }

    /**
     * One pass of the purge, queued so each pass gets its own limits.
     */
    @TestVisible
    private inherited sharing class Pass implements Queueable {
        /**
         * Purges one page of each kind and queues another pass while more is left. Tests run one
         * pass, because a test cannot chain queued jobs.
         * @param context the queueable context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer('PW_RetentionPurgeJob'));
            if (purgeOnePage() && !Test.isRunningTest()) {
                System.enqueueJob(new Pass());
            }
        }
    }
}
