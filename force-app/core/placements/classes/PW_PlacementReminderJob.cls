/**
 * Every Monday at 06:00, emails the staff supervisor (or owner) of each active placement that ends
 * in the next 30 days (Placements.remindEndingPlacements), 200 placements a batch, one email each.
 * Runs in user mode as the admin who scheduled it. A batch whose sends are refused is logged and
 * never stops the other batches.
 */
public with sharing class PW_PlacementReminderJob implements Schedulable, Database.Batchable<SObject>, PW_JobCatalog.ScheduledJob {
    /** Placements per batch; Messaging.sendTemplated takes at most 200 sends a call. */
    public static final Integer BATCH_SIZE = 200;

    private static final String LOG_SOURCE = 'PW_PlacementReminderJob';
    private static final String TEMPLATE = 'PW_Placement_Ending';

    /**
     * Runs every Monday at 06:00.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 6 ? * MON';
    }

    /**
     * Starts the batch.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        Database.executeBatch(new PW_PlacementReminderJob(), BATCH_SIZE);
    }

    /**
     * Every active placement that ends from today through 30 days from today.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Date today = Date.today();
        return new PW_PlacementsCoreSelector(AccessLevel.USER_MODE)
            .endingLocator(today, today.addDays(PW_PlacementsCoreService.REMINDER_DAYS));
    }

    /**
     * Sends the reminders for one batch.
     * @param context the batch context
     * @param scope at most 200 placements
     */
    public void execute(Database.BatchableContext context, List<PW_Placement__c> scope) {
        try {
            remind(scope);
        } catch (PW_Exception refused) {
            PW_ErrorLog.log(LOG_SOURCE, refused);
        }
    }

    /**
     * Nothing to do after the last batch.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        return;
    }

    /**
     * Sends one PW_Placement_Ending email per placement, to its staff supervisor or else its owner
     * when that is a user (not a queue). Placements.remindEndingPlacements and each batch use it.
     * @param placements at most 200 placements, read with PW_PlacementsCoreSelector's fields
     * @return how many reminders were sent
     */
    public static Integer remind(List<PW_Placement__c> placements) {
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        String base = URL.getOrgDomainUrl().toExternalForm() + '/';
        for (PW_Placement__c placement : placements) {
            Id recipient = placement.PW_Supervisor_User__c ?? placement.OwnerId;
            if (recipient.getSObjectType() == User.SObjectType) {
                PW_TemplatedSendDto send = new PW_TemplatedSendDto();
                send.userId = recipient;
                send.templateKey = TEMPLATE;
                send.relatedRecordId = placement.Id;
                send.mergeValues = new Map<String, String>{
                    'who' => placement.PW_Contact__r?.Name,
                    'role' => placement.PW_Role__r?.Name,
                    'end' => placement.PW_End_Date__c?.format(),
                    'link' => base + placement.Id
                };
                sends.add(send);
            }
        }
        Integer sent = 0;
        if (sends.isEmpty()) {
            return sent;
        }
        for (PW_RecordResultDto result : PW_MessagingServices.sends().sendTemplated(sends)) {
            sent += result.success == true ? 1 : 0;
        }
        return sent;
    }
}
