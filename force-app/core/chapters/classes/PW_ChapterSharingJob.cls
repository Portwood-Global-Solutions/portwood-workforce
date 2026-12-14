/**
 * Chapter sharing in the background. Nightly (scheduled, 02:30) it first queues the all-staff member
 * pass and calls Chapters.recalculateSharing for every chapter, 200 at a time, so the chapter groups
 * and PW_All_Staff are in step; then it walks each object in PW_ChaptersSharingRecords, 200 at a time,
 * and calls Chapters.shareChapterRecords so shares follow each record's chapter path (or go to all staff
 * when it has none, or Chapters is off). After a good run it reads only records made or changed since
 * that run began, or whose Person, Program, Role, or chapter changed since then (A23), never every row;
 * after a failed run, or when there is none, it reads every record to repair sharing.
 * PW_ChapterMembersJob brings group members in step after Chapters.recalculateSharing.
 *
 * Why system mode: the nightly pass must find every chapter record, whoever owns it, to repair
 * sharing drift; it reads only record Ids and passes them to the Sharing service. Its queries name only
 * objects and fields from PW_ChaptersSharingRecords (constants) and bind every value.
 */
public with sharing class PW_ChapterSharingJob implements Database.Batchable<SObject>, Schedulable, PW_JobCatalog.ScheduledJob {
    private static final Integer BATCH_SIZE = 200;
    /** The most rows a query locator can return. */
    private static final Integer MAX_ROWS = 50000000;
    /** A run's batches all start within this many hours of its last one. */
    private static final Integer RUN_HOURS = 12;
    private final Integer step;
    private final Datetime since;

    /**
     * The full pass, from its first object.
     */
    public PW_ChapterSharingJob() {
        this(0, null);
    }

    @TestVisible
    private PW_ChapterSharingJob(Integer step) {
        this(step, null);
    }

    @TestVisible
    private PW_ChapterSharingJob(Integer step, Datetime since) {
        this.step = step;
        this.since = since;
    }

    /**
     * Runs nightly at 02:30, as the score's job list says.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 2 * * ?';
    }

    /**
     * Starts the nightly pass, from the start of the last good run.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        PW_ChapterMembersJob.syncMembersLater(new List<Id>());
        Database.executeBatch(new PW_ChapterSharingJob(0, lastGoodRun()), BATCH_SIZE);
    }

    /**
     * When the last run began, if every one of its batches finished with no error.
     * @return its start, or null to read every record
     */
    @TestVisible
    private static Datetime lastGoodRun() {
        List<AsyncApexJob> jobs = [
            SELECT CreatedDate, Status, NumberOfErrors
            FROM AsyncApexJob
            WHERE ApexClass.Name = 'PW_ChapterSharingJob' AND JobType = 'BatchApex'
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT 100
        ];
        return goodRunStart(jobs, PW_ChaptersSharingRecords.ROWS.size() + 1);
    }

    @TestVisible
    private static Datetime goodRunStart(List<AsyncApexJob> jobs, Integer steps) {
        if (jobs.isEmpty()) {
            return null;
        }
        Datetime cutoff = jobs[0].CreatedDate.addHours(-RUN_HOURS);
        Datetime start;
        Integer batches = 0;
        for (AsyncApexJob job : jobs) {
            if (job.CreatedDate < cutoff) {
                break;
            }
            if (job.Status != 'Completed' || job.NumberOfErrors > 0) {
                return null;
            }
            start = job.CreatedDate;
            batches++;
        }
        return batches >= steps ? start : null;
    }

    /**
     * The records of this step's object: chapters first, then each chapter-shared object.
     * @param context the batch
     * @return the records
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        if (step == 0) {
            return Database.getQueryLocator([SELECT Id FROM PW_Chapter__c WITH SYSTEM_MODE LIMIT :MAX_ROWS]);
        }
        PW_ChaptersSharingRecords.Row row = PW_ChaptersSharingRecords.ROWS[step - 1];
        String query = 'SELECT Id FROM ' + row.recordType;
        if (since != null) {
            query += ' WHERE ' + String.join(new List<String>(row.changeDates()), ' >= :since OR ') + ' >= :since';
        }
        return Database.getQueryLocatorWithBinds(
            query + ' LIMIT :maxRows',
            new Map<String, Object>{ 'since' => since, 'maxRows' => MAX_ROWS },
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Recalculates one batch of chapters, or shares one batch of records.
     * @param context the batch
     * @param scope up to 200 records
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        List<Id> ids = new List<Id>(new Map<Id, SObject>(scope).keySet());
        if (step == 0) {
            new PW_ChaptersSharingService().recalculateSharing(ids);
        } else {
            new PW_ChaptersSharingService().shareChapterRecords(ids);
        }
    }

    /**
     * Moves on to the next object until every object is done.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        if (step < PW_ChaptersSharingRecords.ROWS.size()) {
            Database.executeBatch(new PW_ChapterSharingJob(step + 1, since), BATCH_SIZE);
        }
    }
}
