/**
 * Chapter sharing in the background. Nightly (scheduled, 02:30) it walks every Program,
 * Time Entry, Application, Placement, and Team Day Request that names a chapter, 200 at a
 * time, and calls Chapters.shareChapterRecords so shares follow each record's Chapter field.
 * PW_ChapterMembersJob brings chapter group members in step after Chapters.recalculateSharing.
 *
 * Why system mode: the nightly pass must find every chapter record, whoever owns it, to repair
 * sharing drift; it reads only record Ids and passes them to the Sharing service.
 */
public with sharing class PW_ChapterSharingJob implements Database.Batchable<SObject>, Schedulable, PW_JobCatalog.ScheduledJob {
    private static final Integer BATCH_SIZE = 200;
    private static final Integer LAST_STEP = 4;
    private final Integer step;

    /**
     * The nightly pass, from its first object.
     */
    public PW_ChapterSharingJob() {
        this(0);
    }

    @TestVisible
    private PW_ChapterSharingJob(Integer step) {
        this.step = step;
    }

    /**
     * Runs nightly at 02:30, as the score's job list says.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 2 * * ?';
    }

    /**
     * Starts the nightly pass.
     * @param context the schedule
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_ChapterSharingJob(), BATCH_SIZE);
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
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Time_Entry__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when 2 {
                return Database.getQueryLocator(
                    [SELECT Id FROM PW_Application__c WHERE PW_Chapter__c != NULL WITH SYSTEM_MODE]
                );
            }
            when 3 {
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
     * Moves on to the next object until all five are done.
     * @param context the batch
     */
    public void finish(Database.BatchableContext context) {
        if (step < LAST_STEP) {
            Database.executeBatch(new PW_ChapterSharingJob(step + 1), BATCH_SIZE);
        }
    }
}
