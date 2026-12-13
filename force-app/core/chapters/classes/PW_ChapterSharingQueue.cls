/**
 * Shares records soon after they are made or moved, instead of at the nightly run. Each
 * Chapters.queueSharing call queues its own run with its own records while the transaction has a
 * Queueable left (a queued job keeps the Ids it was queued with, so later calls cannot join an earlier
 * run); the run calls Chapters.shareChapterRecords for them 200 at a time. With no Queueable left a call
 * queues nothing and answers 0, never throwing, and the nightly PW_ChapterSharingJob shares those
 * records; a Queueable caller that gets 0 should hand the Ids to its own next link. A failure is logged
 * to PW_ErrorLog and the nightly run repairs it.
 */
public with sharing class PW_ChapterSharingQueue implements Queueable {
    private static final Integer PER_CALL = 200;
    private final Set<Id> recordIds;

    private PW_ChapterSharingQueue(Set<Id> recordIds) {
        this.recordIds = recordIds;
    }

    /**
     * Queues a run for the given records, if the transaction has a Queueable left.
     * @param recordIds the records to share
     * @return how many records were queued; none when no Queueable is left, and the nightly run shares them
     */
    public static Integer add(Set<Id> recordIds) {
        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        System.enqueueJob(new PW_ChapterSharingQueue(new Set<Id>(recordIds)));
        return recordIds.size();
    }

    /**
     * Shares the queued records, 200 at a time.
     * @param context the queue
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_ChapterMembersJob.FailureLog('PW_ChapterSharingQueue'));
        List<Id> chunk = new List<Id>();
        for (Id recordId : recordIds) {
            chunk.add(recordId);
            if (chunk.size() == PER_CALL) {
                share(chunk);
                chunk = new List<Id>();
            }
        }
        if (!chunk.isEmpty()) {
            share(chunk);
        }
    }

    private static void share(List<Id> chunk) {
        try {
            PW_ChaptersServices.sharing().shareChapterRecords(chunk);
        } catch (PW_Exception error) {
            PW_ErrorLog.log('PW_ChapterSharingQueue', error);
        }
    }
}
