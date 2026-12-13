/**
 * Shares records soon after they are made or moved, instead of at the nightly run. Chapters.queueSharing
 * adds record Ids to this transaction's one queued run; the run calls Chapters.shareChapterRecords for
 * them 200 at a time. A failure is logged to PW_ErrorLog and the nightly PW_ChapterSharingJob repairs it.
 */
public with sharing class PW_ChapterSharingQueue implements Queueable {
    private static final Integer PER_CALL = 200;
    private static PW_ChapterSharingQueue pending;
    private final Set<Id> recordIds = new Set<Id>();

    /**
     * Adds records to this transaction's queued run, queuing the run the first time.
     * @param recordIds the records to share
     * @return how many records were added; none when no job may be queued, and the nightly run shares them
     */
    public static Integer add(Set<Id> recordIds) {
        if (pending == null && Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        if (pending == null) {
            pending = new PW_ChapterSharingQueue();
            pending.recordIds.addAll(recordIds);
            System.enqueueJob(pending);
        } else {
            pending.recordIds.addAll(recordIds);
        }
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
