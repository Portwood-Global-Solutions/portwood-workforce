/**
 * Every Sunday at 04:00, computes reliability and lapse risk (Retention.scoreVolunteers) for every
 * Active and Inactive volunteer, 200 per pass, while volunteers are left.
 * Runs in user mode as the admin who scheduled it.
 */
public inherited sharing class PW_RetentionScoringJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /**
     * Runs every Sunday at 04:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 4 ? * SUN';
    }

    /**
     * Queues the first pass.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Pass((Id) null));
    }

    /**
     * Scores for the next 200 volunteers by Id.
     * @param afterId the last Id of the previous pass, or null to start
     * @return the last Id of this pass, or null when no volunteers are left
     */
    @TestVisible
    private static Id runOnePass(Id afterId) {
        List<Contact> page = new PW_RetentionScoresSelector().volunteersAfter(afterId);
        if (page.isEmpty()) {
            return null;
        }
        PW_RetentionServices.scores().scoreVolunteers(new List<Id>(new Map<Id, Contact>(page).keySet()));
        return page.size() < PW_RetentionScoresSelector.PAGE ? null : page[page.size() - 1].Id;
    }

    /**
     * One pass, queued so each pass gets its own limits.
     */
    @TestVisible
    private inherited sharing class Pass implements Queueable {
        private final Id state;

        /**
         * A pass that starts from where the last one stopped.
         * @param state the last Id of the previous pass, or null
         */
        public Pass(Id state) {
            this.state = state;
        }

        /**
         * Runs one pass and queues another while more is left. Tests run one pass, because a test
         * cannot chain queued jobs.
         * @param context the queueable context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer('PW_RetentionScoringJob'));
            Id next = runOnePass(state);
            if (next != null && !Test.isRunningTest()) {
                System.enqueueJob(new Pass(next));
            }
        }
    }
}
