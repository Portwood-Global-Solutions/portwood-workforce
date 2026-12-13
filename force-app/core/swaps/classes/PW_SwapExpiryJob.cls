/**
 * Every hour, expires shift swap offers and claims on shifts that have started, through
 * Swaps.expireSwaps. Swaps it cannot reach in one run (more than the service reads at once) are
 * left for the next hour.
 *
 * Why without sharing: this is a system job. Swaps belong to the people who offered them, so no
 * single user can see them all, and a swap on a shift that has started must close whoever owns it.
 * The service reads and writes through PW_SwapsSwapsSystem.
 */
public without sharing class PW_SwapExpiryJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /**
     * Runs at the top of every hour.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 * * * ?';
    }

    /**
     * Expires the swaps. A failure is logged to PW_ErrorLog and the next hour tries again.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        try {
            PW_SwapsServices.swaps().expireSwaps(Datetime.now());
        } catch (Exception error) {
            PW_ErrorLog.log('PW_SwapExpiryJob', error);
        }
    }
}
