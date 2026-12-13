/**
 * Brings chapter groups in step after Chapter Staff changes. The first Chapter Staff save of a
 * transaction queues its one job with the changed chapters; the job runs Chapters.syncMembers for them,
 * 200 at a time, in its own transaction, because group members are setup records. A queued job keeps
 * the state it had when queued, so later saves in the same transaction cannot join it; the nightly run
 * brings their chapters in step. A failure is
 * logged to PW_ErrorLog and the nightly PW_ChapterSharingJob repairs it.
 */
public with sharing class PW_ChapterStaffSyncJob implements Queueable {
    private static final Integer PER_CALL = 200;
    private static Boolean queued = false;
    private final Set<Id> chapterIds = new Set<Id>();

    /**
     * Queues this transaction's one sync with the given chapters.
     * @param chapterIds the chapters whose staff changed
     * @return how many chapters were queued; none when this transaction already queued its sync or no job
     * may be queued, and the nightly run repairs them
     */
    public static Integer queue(Set<Id> chapterIds) {
        if (queued || Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        PW_ChapterStaffSyncJob sync = new PW_ChapterStaffSyncJob();
        sync.chapterIds.addAll(chapterIds);
        System.enqueueJob(sync);
        queued = true;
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
