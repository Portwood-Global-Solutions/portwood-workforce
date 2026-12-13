/**
 * Every night at 04:30, moves volunteers between Active and Inactive (Retention.runLifecycle);
 * while a pass moves a full page either way, another pass is queued.
 * Runs in user mode as the admin who scheduled it.
 */
public inherited sharing class PW_LifecycleJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /**
     * Runs every night at 04:30.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 4 * * ?';
    }

    /**
     * Queues the first pass.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Pass(Date.today()));
    }

    /**
     * Runs the lifecycle pass once.
     * @param asOf the day to measure from
     * @return the same day when a page was full, so more may be left, else null
     */
    @TestVisible
    private static Date runOnePass(Date asOf) {
        PW_LifecycleResultDto result = PW_RetentionServices.scores().runLifecycle(asOf);
        Integer fullest = Math.max(result.inactivated, result.reactivated);
        return fullest >= PW_RetentionScoresSelector.LIFECYCLE_PAGE ? asOf : null;
    }

    /**
     * One pass, queued so each pass gets its own limits.
     */
    @TestVisible
    private inherited sharing class Pass implements Queueable {
        private final Date state;

        /**
         * A pass that starts from where the last one stopped.
         * @param state the day to measure from
         */
        public Pass(Date state) {
            this.state = state;
        }

        /**
         * Runs one pass and queues another while more is left. Tests run one pass, because a test
         * cannot chain queued jobs.
         * @param context the queueable context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer('PW_LifecycleJob'));
            Date next = runOnePass(state);
            if (next != null && !Test.isRunningTest()) {
                System.enqueueJob(new Pass(next));
            }
        }
    }
}
