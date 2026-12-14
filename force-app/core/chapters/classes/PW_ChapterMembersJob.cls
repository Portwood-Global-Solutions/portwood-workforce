/**
 * Brings chapter group members in step after Chapters.recalculateSharing. Group members are setup
 * records that may not change in a transaction that changed other records, so this runs as its own
 * queued job; a failure is logged to PW_ErrorLog and the next recalculation repairs it.
 */
public with sharing class PW_ChapterMembersJob implements Queueable {
    private final List<Id> chapterIds;

    /**
     * A member pass for some chapters.
     * @param chapterIds the chapters whose group members to bring in step
     */
    public PW_ChapterMembersJob(List<Id> chapterIds) {
        this.chapterIds = chapterIds;
    }

    /**
     * Queues the member pass, or runs it now when no more jobs may be queued.
     * @param chapterIds the chapters whose group members to bring in step
     */
    public static void syncMembersLater(List<Id> chapterIds) {
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new PW_ChapterMembersJob(chapterIds));
        } else {
            new PW_ChaptersSharingService().syncMembers(chapterIds);
        }
    }

    /**
     * Brings the chapters' group members in step.
     * @param context the queue
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new FailureLog());
        new PW_ChaptersSharingService().syncMembers(chapterIds);
    }

    /**
     * Logs a chapter sharing job that failed, so an admin can see it.
     */
    public class FailureLog implements Finalizer {
        private final String source;

        /**
         * A failure log for the member pass.
         */
        public FailureLog() {
            this('PW_ChapterMembersJob');
        }

        /**
         * A failure log for another chapter sharing job.
         * @param source the job class to name in the log
         */
        public FailureLog(String source) {
            this.source = source;
        }

        /**
         * Logs the failure, if any.
         * @param context the finished queued job
         */
        public void execute(FinalizerContext context) {
            if (context.getResult() == ParentJobResult.UNHANDLED_EXCEPTION) {
                PW_ErrorLog.log(source, context.getException(), String.valueOf(context.getAsyncApexJobId()));
            }
        }
    }
}
