/**
 * Moves an event's waitlist up after a volunteer cancels: the same fill as promoteEventWaitlists
 * (PW_EventRegistrationOnlineHolds), so a free ticket is booked and a paid one is held for payment.
 * It runs as a Queueable so the cancel stays inside its own budget.
 *
 * The cancel may come from the portal, where the Queueable runs as the site guest user, who has no
 * object access. So it reads the event and its registrations through PW_EventRegistrationOnlineSystem.
 * The event Id comes from the registration the service has already tied to the signed-in identity,
 * never from the client.
 */
public with sharing class PW_EventWaitlistQueue implements Queueable {
    /** Tests set this to stand for a transaction with no Queueable left. */
    @TestVisible
    private static Integer queueableLimit;
    private final Set<Id> eventIds;

    /**
     * Builds the job for some events.
     * @param eventIds the events whose waitlists move up
     */
    public PW_EventWaitlistQueue(Set<Id> eventIds) {
        this.eventIds = eventIds;
    }

    /**
     * Queues the job for one event when this transaction may still add a Queueable. When it may not,
     * the hourly PW_EventHoldJob fills the spot instead.
     * @param eventId the event
     * @return true when the job was queued
     */
    public static Boolean enqueueFor(Id eventId) {
        Integer allowed = queueableLimit ?? Limits.getLimitQueueableJobs();
        if (eventId == null || Limits.getQueueableJobs() >= allowed) {
            return false;
        }
        System.enqueueJob(new PW_EventWaitlistQueue(new Set<Id>{ eventId }));
        return true;
    }

    /**
     * Fills the freed spots on the published events.
     * @param context the Queueable context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new Outcome());
        List<PW_Event__c> published = new List<PW_Event__c>();
        for (PW_Event__c event : PW_EventRegistrationOnlineSystem.eventsById(eventIds)) {
            if (event.PW_Status__c == PW_EventRegistrationOnlineRules.PUBLISHED) {
                published.add(event);
            }
        }
        if (published.isEmpty()) {
            return;
        }
        new PW_EventRegistrationOnlineHolds(
                published,
                PW_EventRegistrationOnlineSystem.liveRegistrations(new Map<Id, PW_Event__c>(published).keySet())
            )
            .fill();
    }

    /**
     * Logs a failed run for staff. The spot is not lost: PW_EventHoldJob fills it within the hour.
     */
    public with sharing class Outcome implements Finalizer {
        /**
         * Logs the error when the job failed.
         * @param context the finalizer context
         */
        public void execute(FinalizerContext context) {
            if (context.getResult() == ParentJobResult.UNHANDLED_EXCEPTION) {
                PW_ErrorLog.log('PW_EventWaitlistQueue', context.getException());
            }
        }
    }
}
