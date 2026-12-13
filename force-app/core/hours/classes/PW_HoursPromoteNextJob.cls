/**
 * Hands spots left by no-shows to the waitlist through Waitlist.promoteNext, after the roster
 * changes that marked them commit (HRS-001). Queued by PW_HoursRosterRun. Runs as the user who
 * queued it, with sharing; errors go to PW_ErrorLog through PW_JobFinalizer.
 */
public with sharing class PW_HoursPromoteNextJob implements Queueable {
    private final List<Id> shiftIds;

    /**
     * Builds the job for the shifts that lost someone to a no-show.
     * @param shiftIds the shifts
     */
    public PW_HoursPromoteNextJob(List<Id> shiftIds) {
        this.shiftIds = shiftIds;
    }

    /**
     * Calls Waitlist.promoteNext for the shifts.
     * @param context the platform's job context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer('PW_HoursPromoteNextJob'));
        PW_WaitlistServices.core().promoteNext(shiftIds);
    }
}
