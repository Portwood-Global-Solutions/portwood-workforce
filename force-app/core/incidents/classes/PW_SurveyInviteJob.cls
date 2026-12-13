/**
 * Sends the survey invites each hour (INC-002): Incidents.sendSurveyInvites emails the survey link
 * once to each person who completed a shift or attended an event that ended in the last week.
 *
 * Scheduled from the job catalog, it queues the inner Run class, so a failure is logged by the job
 * finalizer. One run sends at most 200 invites, oldest first; a bigger backlog goes out over the
 * next hours, well inside the week a survey stays open. Salesforce does not let one class be both
 * Queueable and Schedulable.
 */
public inherited sharing class PW_SurveyInviteJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    private static final String SOURCE = 'PW_SurveyInviteJob';

    /**
     * Runs ten minutes past every hour.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 10 * * * ?';
    }

    /**
     * Queues the invites.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Run());
    }

    /** Sends one run's worth of invites. */
    public class Run implements Queueable {
        /**
         * Sends invites as of now.
         * @param context the job context, or null when run inline
         */
        public void execute(QueueableContext context) {
            if (context != null) {
                System.attachFinalizer(new PW_JobFinalizer(SOURCE));
            }
            PW_IncidentsServices.surveys().sendSurveyInvites(Datetime.now());
        }
    }
}
