/**
 * Chapter sharing in the background. Nightly (scheduled, 02:30) it walks every Program, volunteer
 * Contact, Time Entry, Application, Placement, and Team Day Request that names a chapter, 200 at a
 * time, and calls Chapters.shareChapterRecords so shares follow each record's Chapter field. As a
 * queued job it brings chapter group members in step after Chapters.recalculateSharing, in its own
 * transaction, because group members may not change in a transaction that changed other records.
 *
 * Why system mode: the nightly pass must find every chapter record, whoever owns it, to repair
 * sharing drift; it reads only record Ids and passes them to the Sharing service.
 */
public with sharing class PW_ChapterSharingJob implements Database.Batchable<SObject>, Queueable, Schedulable, Finalizer {
    private static final Integer BATCH_SIZE = 200;
    private static final Integer LAST_STEP = 5;
    private final Integer step;
    private final List<Id> chapterIds;

    /**
     * The nightly pass, from its first object.
     */
    public PW_ChapterSharingJob() {
        this(0, null);
    }

    @TestVisible
    private PW_ChapterSharingJob(Integer step, List<Id> chapterIds) {
        this.step = step;
        this.chapterIds = chapterIds;
    }

    /**
     * Queues the member pass for some chapters, or runs it now when no more jobs may be queued.
     * @param chapterIds the chapters whose group members to bring in step
     */
    public static void syncMembersLater(List<Id> chapterIds) {
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new PW_ChapterSharingJob(0, chapterIds));
        } else {
            new PW_ChaptersSharingService().syncMembers(chapterIds);
        }
    }

    /**
     * Starts the nightly pass.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_ChapterSharingJob(), BATCH_SIZE);
    }

    /**
     * Brings the queued chapters' group members in step.
     * @param context the queue
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_ChapterSharingJob(0, chapterIds));
        new PW_ChaptersSharingService().syncMembers(chapterIds);
    }

    /**
     * Logs a member pass that failed, so an admin can see it and the nightly pass can repair it.
     * @param context the finished queued job
     */
    public void execute(FinalizerContext context) {
        if (context.getResult() == ParentJobResult.UNHANDLED_EXCEPTION) {
            PW_ErrorLog.log('PW_ChapterSharingJob', context.getException(), String.valueOf(context.getAsyncApexJobId()));
        }
    }

    /**
     * The records of this step's object that name a chapter.
     * @param context the batch
     * @return the records
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        switch on step {
            when 0 {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Program__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when 1 {
                return Database.getQueryLocator([SELECT Id FROM Contact WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]);
            }
            when 2 {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Time_Entry__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when 3 {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Application__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when 4 {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Placement__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when else {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Team_Day_Request__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
        }
    }

    /**
     * Shares one batch of records with their chapters.
     * @param context the batch
     * @param scope up to 200 records
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        new PW_ChaptersSharingService().shareChapterRecords(new List<Id>(new Map<Id, SObject>(scope).keySet()));
    }

    /**
     * Moves on to the next object until all six are done.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        if (step < LAST_STEP) {
            Database.executeBatch(new PW_ChapterSharingJob(step + 1, null), BATCH_SIZE);
        }
    }
}
