/**
 * Shares records soon after they are made or moved, instead of at the nightly run. The first
 * Chapters.queueSharing call of a transaction queues one run with its records; the run calls
 * Chapters.shareChapterRecords for them 200 at a time. A queued job keeps the state it had when it was
 * queued, so a later call in the same transaction cannot join it: it queues nothing and answers 0, and
 * the nightly PW_ChapterSharingJob shares those records. Never queuing a second job keeps the rest of
 * the transaction's Queueable limit for other code. A failure is logged to PW_ErrorLog and the nightly
 * run repairs it.
 */
public with sharing class PW_ChapterSharingQueue implements Queueable {
    private static final Integer PER_CALL = 200;
    private static Boolean queued = false;
    private final Set<Id> recordIds = new Set<Id>();

    /**
     * Queues this transaction's one run with the given records.
     * @param recordIds the records to share
     * @return how many records were queued; none when this transaction already queued its run or no job
     * may be queued, and the nightly run shares them
     */
    public static Integer add(Set<Id> recordIds) {
        if (queued || Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            return 0;
        }
        PW_ChapterSharingQueue run = new PW_ChapterSharingQueue();
        run.recordIds.addAll(recordIds);
        System.enqueueJob(run);
        queued = true;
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
