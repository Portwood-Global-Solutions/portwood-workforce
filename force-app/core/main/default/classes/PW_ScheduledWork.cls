/**
 * The one Schedulable class in Portwood (A50, docs/build/job-catalog.md). The job catalog
 * schedules `new PW_ScheduledWork('<job class name>')`; the class name is its only state. When it
 * runs, it finds the job with Type.forName and starts it, so a scheduled job holds no Portwood code
 * but this class and PW_ScheduledJob, and every job can change in an upgrade.
 *
 * A name that no longer resolves to a Portwood job (renamed or removed in an upgrade) stops its own
 * schedule and fails once, naming the class.
 *
 * This class names no Portwood class, object, field, or label but PW_ScheduledJob, and never
 * changes after the first release: an upgrade that changed it would fail in every org that has a
 * Portwood job scheduled.
 */
public inherited sharing class PW_ScheduledWork implements Schedulable {
    private static final Pattern JOB_NAME = Pattern.compile('^PW_[A-Za-z0-9_]*Job$');

    private final String className;

    /**
     * Builds the runner for one job.
     * @param className the job's Apex class name
     */
    public PW_ScheduledWork(String className) {
        this.className = className;
    }

    /**
     * Starts the job. Until every job is converted, a job that is still Schedulable runs through
     * its own execute() with this context.
     * @param context the scheduler context
     */
    public void execute(SchedulableContext context) {
        Object job = jobNamed(className);
        if (job instanceof PW_ScheduledJob) {
            ((PW_ScheduledJob) job).start();
            return;
        }
        if (job instanceof Schedulable) {
            ((Schedulable) job).execute(context);
            return;
        }
        if (context != null && context.getTriggerId() != null) {
            System.abortJob(context.getTriggerId());
        }
        throw new MissingJobException(
            'Portwood scheduled job ' + className + ' is not a Portwood job any more, so its schedule is stopped'
        );
    }

    private static Object jobNamed(String className) {
        if (String.isBlank(className) || !JOB_NAME.matcher(className).matches()) {
            return null;
        }
        Type jobType = Type.forName(className);
        if (jobType == null) {
            return null;
        }
        try {
            return jobType.newInstance();
        } catch (Exception error) {
            // A class without a public no-argument constructor is not a job this runner can start.
            return null;
        }
    }

    /**
     * Thrown when the scheduled class name is not a Portwood job.
     */
    public class MissingJobException extends Exception {
    }
}
