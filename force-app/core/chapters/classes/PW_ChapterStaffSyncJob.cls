/**
 * Brings chapter groups in step after Chapter Staff changes. Each Chapter Staff save (each trigger chunk)
 * queues its own job with the chapters it changed while the transaction has a Queueable left; the job
 * runs Chapters.syncMembers for them, 200 at a time, in its own transaction, because group members are
 * setup records. With no Queueable left nothing is queued and the save goes on; the nightly
 * PW_ChapterSharingJob brings those chapters in step. A failure is logged to PW_ErrorLog and the
 * nightly run repairs it.
 */
public with sharing class PW_ChapterStaffSyncJob implements Queueable {
    private static final Integer PER_CALL = 200;
    private final Set<Id> chapterIds;

    private PW_ChapterStaffSyncJob(Set<Id> chapterIds) {
        this.chapterIds = chapterIds;
    }

    /**
     * Queues a sync for the given chapters, if the transaction has a Queueable left.
     * @param chapterIds the chapters whose staff changed
     * @return how many chapters were queued; none when no Queueable is left, and the nightly run repairs them
     */
    public static Integer queue(Set<Id> chapterIds) {
        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        System.enqueueJob(new PW_ChapterStaffSyncJob(new Set<Id>(chapterIds)));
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
