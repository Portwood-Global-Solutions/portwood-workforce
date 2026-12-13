/**
 * Sends the survey invites each hour (INC-002): Incidents.sendSurveyInvites emails the survey link
 * once to each person who completed a shift or attended an event that ended in the last 3 days.
 *
 * Scheduled from the job catalog, it queues the inner Run class, so a failure is logged by the job
 * finalizer. One run sends at most 200 invites, oldest first; while a run is full and got somewhere,
 * it queues the next run, at most MAX_RUNS runs from each hourly start. Salesforce does not let one
 * class be both Queueable and Schedulable.
 */
public inherited sharing class PW_SurveyInviteJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /** The most runs one hourly start makes, so a backlog cannot keep the queue busy. */
    public static final Integer MAX_RUNS = 10;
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

    /** Sends one run's worth of invites, and queues the next run while invites are left. */
    public class Run implements Queueable {
        private final Integer runNumber;

        /** The first run of an hour. */
        public Run() {
            this(1);
        }

        /**
         * A later run of the same hour.
         * @param runNumber which run this is, from 1
         */
        public Run(Integer runNumber) {
            this.runNumber = runNumber;
        }

        /**
         * Sends invites as of now, then queues the next run when this one was full and got
         * somewhere, up to MAX_RUNS.
         * @param context the job context, or null when run inline
         */
        public void execute(QueueableContext context) {
            if (context != null) {
                System.attachFinalizer(new PW_JobFinalizer(SOURCE));
            }
            PW_IncidentsServices.surveys().sendSurveyInvites(Datetime.now());
            if (PW_IncidentsSurveysInvites.invitesLeft() && runNumber < MAX_RUNS) {
                System.enqueueJob(new Run(runNumber + 1));
            }
        }
    }
}
