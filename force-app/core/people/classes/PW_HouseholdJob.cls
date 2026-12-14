/**
 * Nightly at 01:30: gives every volunteer still without an Account a household Account of their
 * own (People.assignHouseholds, A15), 200 at a time. It is the backfill for Contacts made before
 * households existed, loaded with triggers off, or made by other apps, and it retries any
 * household the Contact trigger could not make. It does not start when Make Households is off or
 * NPSP gives Contacts their Accounts. A catalog job (PW_JobCatalog).
 *
 * Why system mode and without sharing: a Contact with no Account is private to its owner, so no
 * single user can see every volunteer who needs a household. The job reads only Contact Ids and
 * passes them to the People service.
 */
public without sharing class PW_HouseholdJob implements Schedulable, Database.Batchable<SObject>, Database.Stateful, PW_JobCatalog.ScheduledJob {
    /** Contacts per batch: the most assignHouseholds takes in one call. */
    public static final Integer BATCH_SIZE = 200;
    private static final String SOURCE = 'PW_HouseholdJob';

    @TestVisible
    private Integer given = 0;

    /**
     * Runs every night at 01:30.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 30 1 * * ?';
    }

    /**
     * Starts the batch, when households are made in this org.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        if (PW_PeopleHouseholdsSystem.appliesToThisOrg()) {
            Database.executeBatch(new PW_HouseholdJob(), BATCH_SIZE);
        }
    }

    /**
     * Finds every Contact with a Volunteer Status and no Account.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).everyVolunteerWithoutAccount();
    }

    /**
     * Gives one batch of volunteers their households. An unexpected error is logged (the log
     * survives the rollback) and the batch fails, so the next night tries again.
     * @param context the batch context
     * @param scope up to 200 Contacts
     */
    public void execute(Database.BatchableContext context, List<SObject> scope) {
        try {
            given += PW_PeopleServices.households()
                .assignHouseholds(new List<Id>(new Map<Id, SObject>(scope).keySet()));
        } catch (Exception error) {
            PW_ErrorLog.log(SOURCE, error, context?.getJobId());
            throw error;
        }
    }

    /**
     * Notes how many volunteers were given a household, when there were any, so an admin can see
     * the backfill ran. Each batch logs its own problems.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        if (given > 0) {
            PW_ErrorLog.log(
                new List<PW_ErrorLog.Entry>{
                    new PW_ErrorLog.Entry(
                            SOURCE,
                            'Gave ' + given + ' volunteers a household Account of their own.',
                            PW_ErrorLog.SEVERITY_INFO
                        )
                        .withContext(context?.getJobId())
                }
            );
        }
    }
}
