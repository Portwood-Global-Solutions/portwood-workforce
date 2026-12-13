/**
 * Hands spots left by no-shows to the waitlist through Waitlist.promoteNext, after the roster
 * changes that marked them commit (HRS-001). Queued by PW_HoursRosterRun. Each job hands on at
 * most 50 shifts, the most promoteNext takes in one call (A21), and queues the next job for the
 * rest. Runs as the user who queued it, with sharing; errors go to PW_ErrorLog through
 * PW_JobFinalizer.
 */
public with sharing class PW_HoursPromoteNextJob implements Queueable {
    /** The most shifts Waitlist.promoteNext takes in one call (A21). */
    public static final Integer SHIFTS_PER_CALL = 50;

    /** In a test, the job this one would have chained next: tests cannot chain Queueables. */
    @TestVisible
    private static PW_HoursPromoteNextJob chainedInTest;

    private final List<Id> shiftIds;

    /**
     * Builds the job for the shifts that lost someone to a no-show.
     * @param shiftIds the shifts; any past the first 50 go to the next job
     */
    public PW_HoursPromoteNextJob(List<Id> shiftIds) {
        this.shiftIds = shiftIds;
    }

    /**
     * Calls Waitlist.promoteNext for the first 50 shifts and queues a job for the rest.
     * @param context the platform's job context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer('PW_HoursPromoteNextJob'));
        List<Id> now = new List<Id>();
        List<Id> rest = new List<Id>();
        for (Id shiftId : shiftIds) {
            (now.size() < SHIFTS_PER_CALL ? now : rest).add(shiftId);
        }
        PW_WaitlistServices.core().promoteNext(now);
        if (rest.isEmpty()) {
            return;
        }
        PW_HoursPromoteNextJob next = new PW_HoursPromoteNextJob(rest);
        if (Test.isRunningTest()) {
            chainedInTest = next;
        } else {
            System.enqueueJob(next);
        }
    }

    /**
     * The shifts this job is for, so a test can follow the chain.
     * @return the shifts
     */
    @TestVisible
    private List<Id> shifts() {
        return shiftIds;
    }
}
