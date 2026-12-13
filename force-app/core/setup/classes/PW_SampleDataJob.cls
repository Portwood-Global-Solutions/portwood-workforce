/**
 * Loads one size of sample data from the plan in PW_SampleDataPlan (card SET-008), as a chain of
 * Queueable runs. Each run is one step: up to STEP_ROWS records of the next object, inserted in
 * statements of at most STATEMENT_ROWS rows, ending early once it has used its CPU margin. It
 * remembers the Ids later parent rules need and queues the next run until the plan is done. A
 * failed step is rolled back, goes to PW_ErrorLog with the object and the step, and stops the chain.
 *
 * Why system mode and without sharing: this is a system job that loads the sample data an admin
 * asked for. The plan sets fields that Portwood jobs normally keep (such as a shift pattern's
 * Shifts Made Through), which no permission set lets a person edit, and the records it points at
 * must be found whoever owns them.
 */
public without sharing class PW_SampleDataJob implements Queueable {
    /** The most records one run inserts. */
    public static final Integer STEP_ROWS = 200;
    /** The most rows one insert statement holds. */
    public static final Integer STATEMENT_ROWS = 150;
    /** A run stops making records once it has used this much CPU time. */
    public static final Integer CPU_MARGIN_MS = 20000;
    private static final String SOURCE = 'PW_SampleDataJob';

    /** In tests, the run a step would have queued (a test cannot chain Queueables). */
    @TestVisible
    private static PW_SampleDataJob queuedInTest;

    /** The business Account record types, once read in this transaction. */
    private static List<Id> accountTypes;

    private final String seed;
    private final Map<String, Integer> counts;
    private final PW_SampleDataRules.State state;
    private Integer objectAt = 0;
    private Integer recordAt = 0;
    private Integer step = 1;
    /** Why the chain stopped, when a step failed (also sent to PW_ErrorLog). */
    @TestVisible
    private String failure;

    /**
     * A load of the plan.
     * @param seed the seed: the same seed gives the same records
     * @param counts how many records of each object to make; an object left out gets its plan count
     */
    public PW_SampleDataJob(String seed, Map<String, Integer> counts) {
        this.seed = seed;
        this.counts = counts == null ? new Map<String, Integer>() : counts;
        this.state = new PW_SampleDataRules.State();
        this.state.counts = this.counts;
    }

    /**
     * Whether a sample data load is queued or running, whoever started it.
     * @return true while a PW_SampleDataJob run is waiting or running
     */
    public static Boolean isRunning() {
        return [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = :SOURCE AND Status IN ('Holding', 'Queued', 'Preparing', 'Processing')
                WITH SYSTEM_MODE
            ] > 0;
    }

    /**
     * Runs one step and queues the next.
     * @param context the Queueable context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer(SOURCE));
        if (runStep()) {
            queueNext();
        }
    }

    /**
     * Inserts the next step of records.
     * @return true when the plan has more to load
     */
    @TestVisible
    private Boolean runStep() {
        PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.read();
        skipFinished(plan);
        if (objectAt >= plan.objects.size()) {
            return false;
        }
        PW_SampleDataPlanReader.PlanObject target = plan.objects[objectAt];
        Savepoint before = Database.setSavepoint();
        try {
            insertStep(new PW_SampleDataRules(seed, plan, state), target);
        } catch (Exception error) {
            Database.rollback(before);
            String message =
                'Sample data step ' +
                step +
                ' (' +
                target.apiName +
                ', from record ' +
                (recordAt + 1) +
                ') failed: ' +
                error.getMessage();
            failure = message;
            PW_ErrorLog.log(SOURCE, message, PW_ErrorLog.SEVERITY_ERROR);
            return false;
        }
        step++;
        skipFinished(plan);
        return objectAt < plan.objects.size();
    }

    // Makes up to STEP_ROWS records of one object (fewer once the CPU margin is used), inserts the
    // new parents its rules made (household Accounts), then the records in two statements of at
    // most STATEMENT_ROWS rows (STEP_ROWS is at most twice that), then saves lookups that waited
    // for a record made in the same step (a minor's guardian).
    private void insertStep(PW_SampleDataRules rules, PW_SampleDataPlanReader.PlanObject target) {
        Integer stepEnd = Math.min(countOf(target), recordAt + STEP_ROWS);
        List<SObject> first = new List<SObject>();
        List<SObject> second = new List<SObject>();
        Integer index = recordAt;
        while (index < stepEnd && (index == recordAt || Limits.getCpuTime() < CPU_MARGIN_MS)) {
            SObject record = rules.make(target, index);
            if (record != null) {
                List<SObject> statement = first.size() < STATEMENT_ROWS ? first : second;
                statement.add(record);
            }
            index++;
        }
        rules.links.insertParents(state);
        insertAll(target.apiName, first);
        insertAll(target.apiName, second);
        rules.links.saveWaiting();
        recordAt = index;
    }

    // Inserts one statement's records and keeps their Ids.
    private void insertAll(String objectName, List<SObject> records) {
        if (!records.isEmpty()) {
            PW_SampleDataLinks.useBusinessType(records);
            Database.insert(records, true, AccessLevel.SYSTEM_MODE);
            remember(objectName, records);
        }
    }

    /**
     * The record type sample Accounts get, set explicitly when the org has more than one active Account
     * record type, as a Person Account org does (A17): the user's default if it is a business record
     * type, else the first business one by name. In a Person Account org the business record types are
     * the ones with IsPersonType false, a field only those orgs have, so the query is dynamic. The
     * household rule (SET-009) uses it for the household Accounts it makes.
     * @return the record type Id, or null to leave Account's default
     */
    public static Id businessAccountType() {
        Schema.DescribeSObjectResult account = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        if (accountTypes == null) {
            accountTypes = businessTypes(account.fields.getMap().containsKey('IsPersonAccount'));
        }
        for (Schema.RecordTypeInfo info : account.getRecordTypeInfos()) {
            if (info.isDefaultRecordTypeMapping() && accountTypes.contains(info.getRecordTypeId())) {
                return info.getRecordTypeId();
            }
        }
        return accountTypes.isEmpty() ? null : accountTypes[0];
    }

    // The active business Account record types by name: every active one unless the org has Person
    // Accounts, and none when there is only one (nothing to choose).
    @TestVisible
    private static List<Id> businessTypes(Boolean personAccounts) {
        String soql = 'SELECT Id FROM RecordType WHERE SobjectType = :objectName AND IsActive = true';
        if (personAccounts) {
            soql += ' AND IsPersonType = false';
        }
        List<Id> ids = new List<Id>();
        for (
            SObject row : Database.queryWithBinds(
                soql + ' ORDER BY Name',
                new Map<String, Object>{ 'objectName' => 'Account' },
                AccessLevel.SYSTEM_MODE
            )
        ) {
            ids.add(row.Id);
        }
        if (!personAccounts && ids.size() < 2) {
            ids.clear();
        }
        return ids;
    }

    // Keeps the new Ids for later parent rules.
    private void remember(String objectName, List<SObject> records) {
        if (!state.ids.containsKey(objectName)) {
            state.ids.put(objectName, new List<Id>());
        }
        for (SObject record : records) {
            state.ids.get(objectName).add(record.Id);
        }
    }

    // Moves past objects that are done (or have nothing to make).
    private void skipFinished(PW_SampleDataPlanReader.Plan plan) {
        while (objectAt < plan.objects.size() && recordAt >= countOf(plan.objects[objectAt])) {
            objectAt++;
            recordAt = 0;
        }
    }

    // How many records of an object this load makes.
    private Integer countOf(PW_SampleDataPlanReader.PlanObject target) {
        Integer count = counts.get(target.apiName);
        return count == null ? target.count : count;
    }

    // Queues the next run (in a test, keeps it for the test to run).
    private void queueNext() {
        if (Test.isRunningTest()) {
            queuedInTest = this;
            return;
        }
        System.enqueueJob(this);
    }
}
