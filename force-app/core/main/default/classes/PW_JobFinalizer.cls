/**
 * Finalizer for every Portwood Queueable job. When a job ends with an unhandled exception, the
 * error goes to `PW_ErrorLog` so it is never lost. Attach it first thing in `execute`:
 * `System.attachFinalizer(new PW_JobFinalizer('PW_MyJob'));`.
 *
 * A finalizer runs as the user who queued the job, which for portal work is the guest user; the
 * log is written whether or not that user may publish the error event (red team RT-05).
 */
public inherited sharing class PW_JobFinalizer implements System.Finalizer {
    private final String jobName;

    /**
     * Builds a finalizer for a job.
     * @param jobName the job class name, used as the log source
     */
    public PW_JobFinalizer(String jobName) {
        this.jobName = jobName;
    }

    /**
     * Logs the job's exception, if it had one.
     * @param context the finalizer context from the platform
     */
    public void execute(System.FinalizerContext context) {
        if (context.getResult() == System.ParentJobResult.UNHANDLED_EXCEPTION) {
            PW_ErrorLog.log(jobName, context.getException(), context.getAsyncApexJobId());
        }
    }
}
