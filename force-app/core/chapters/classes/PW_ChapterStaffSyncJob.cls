/**
 * Brings chapter groups in step after Chapter Staff changes. PW_ChapterStaffTriggerHandler adds the
 * changed chapters to this transaction's one queued job; the job runs Chapters.syncMembers for them,
 * 200 at a time, in its own transaction, because group members are setup records. A failure is
 * logged to PW_ErrorLog and the nightly PW_ChapterSharingJob repairs it.
 */
public with sharing class PW_ChapterStaffSyncJob implements Queueable {
    private static final Integer PER_CALL = 200;
    private static PW_ChapterStaffSyncJob pending;
    private final Set<Id> chapterIds = new Set<Id>();

    /**
     * Adds chapters to this transaction's queued job, queuing it the first time.
     * @param chapterIds the chapters whose staff changed
     * @return how many chapters were added; none when no job may be queued, and the nightly run repairs them
     */
    public static Integer queue(Set<Id> chapterIds) {
        if (pending == null && Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        if (pending == null) {
            pending = new PW_ChapterStaffSyncJob();
            pending.chapterIds.addAll(chapterIds);
            System.enqueueJob(pending);
        } else {
            pending.chapterIds.addAll(chapterIds);
        }
        return chapterIds.size();
    }

    /**
     * Brings the chapters' groups in step, 200 chapters at a time.
     * @param context the queue
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_ChapterMembersJob.FailureLog('PW_ChapterStaffSyncJob'));
        List<Id> chunk = new List<Id>();
        for (Id chapterId : chapterIds) {
            chunk.add(chapterId);
            if (chunk.size() == PER_CALL) {
                new PW_ChaptersSharingService().syncMembers(chunk);
                chunk = new List<Id>();
            }
        }
        if (!chunk.isEmpty()) {
            new PW_ChaptersSharingService().syncMembers(chunk);
        }
    }
}
