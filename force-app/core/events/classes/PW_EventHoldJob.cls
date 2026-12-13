/**
 * Every hour, fills freed event spots from the waitlists: first the events with a held paid seat
 * whose Hold Expires has passed unpaid, then upcoming events where someone is waiting, as a safety
 * net for a spot no cancel Queueable reached. It runs promoteEventWaitlists for at most 200 events
 * a run, as the user who scheduled it. Joins the job catalog through PW_JobCatalog.ScheduledJob.
 */
public with sharing class PW_EventHoldJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    private static final Integer MAX_EVENTS = 200;
    private static final String SOURCE = 'PW_EventHoldJob';

    /**
     * Runs every hour, at five past.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 5 * * * ?';
    }

    /**
     * Fills the events that need it.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        run();
    }

    /**
     * Finds the events to fill and runs promoteEventWaitlists for them. A refusal is logged, so the
     * next hour tries again.
     * @return how many registrations were booked or held
     */
    public static Integer run() {
        List<Id> eventIds = new PW_EventRegistrationOnlineSelector().selectEventsToFill(MAX_EVENTS);
        if (eventIds.isEmpty()) {
            return 0;
        }
        try {
            return PW_EventRegistrationServices.online().promoteEventWaitlists(eventIds);
        } catch (PW_Exception error) {
            PW_ErrorLog.log(SOURCE, error);
            return 0;
        }
    }
}
