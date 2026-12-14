/**
 * Tests for PW_JobCatalog and PW_JobFinalizer.
 */
@IsTest(testFor='ApexClass:PW_JobCatalog, ApexClass:PW_JobFinalizer')
private class PW_JobCatalogTest {
    /** The tests' own job-name prefix, so they never see or stop the org's real Portwood jobs. */
    private static final String TEST_PREFIX = 'Portwood test: ';
    /** A job under the real prefix that no catalog job uses; the catalog must leave it alone. */
    private static final String BYSTANDER_NAME = PW_JobCatalog.NAME_PREFIX + 'PW_JobCatalogTestBystander';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static void useTestPrefix() {
        PW_JobCatalog.namePrefix = TEST_PREFIX;
    }

    /**
     * Schedules the bystander under the real prefix, before the test prefix is set.
     * @return the bystander's CronTrigger
     */
    private static CronTrigger scheduleBystander() {
        Id bystanderId = System.schedule(BYSTANDER_NAME, '0 0 4 1 1 ? 2099', new Bystander());
        return bystander(bystanderId);
    }

    private static CronTrigger bystander(Id bystanderId) {
        List<CronTrigger> found = [
            SELECT Id, NextFireTime, CronJobDetail.Name
            FROM CronTrigger
            WHERE Id = :bystanderId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    private static void assertBystanderUntouched(CronTrigger before) {
        CronTrigger after = bystander(before.Id);
        Assert.isNotNull(after, 'A real Portwood: job the test did not make is still scheduled');
        Assert.areEqual(BYSTANDER_NAME, after.CronJobDetail.Name, 'It keeps its name');
        Assert.areEqual(before.NextFireTime, after.NextFireTime, 'It keeps its next run');
    }

    private static PW_JobCatalog.Entry cleanupEntry() {
        for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
            if (entry.className == 'PW_IdentityCleanupJob') {
                return entry;
            }
        }
        return null;
    }

    @IsTest
    static void findsCatalogJobsWithoutAList() {
        System.runAs(runner()) {
            useTestPrefix();
            PW_JobCatalog.Entry entry = cleanupEntry();
            Assert.isNotNull(entry, 'The identity clean-up job is in the catalog');
            Assert.areEqual(TEST_PREFIX + 'PW_IdentityCleanupJob', entry.jobName, 'Job names carry the prefix');
            Assert.areEqual(
                new PW_IdentityCleanupJob().cronExpression(),
                entry.cronExpression,
                'The job sets its own schedule'
            );
            Assert.isNull(entry.cronTriggerId, 'Nothing is scheduled yet');
            for (PW_JobCatalog.Entry other : PW_JobCatalog.entries()) {
                Assert.areNotEqual(
                    'PW_MagicLinkEmailJob',
                    other.className,
                    'A Queueable that is not scheduled is not a catalog job'
                );
            }
        }
    }

    @IsTest
    static void schedulesOnceAndUnschedules() {
        System.runAs(runner()) {
            Test.startTest();
            CronTrigger before = scheduleBystander();
            useTestPrefix();
            PW_JobCatalog.Entry scheduled = PW_JobCatalog.schedule('pw_identitycleanupjob');
            Assert.isNotNull(scheduled.cronTriggerId, 'The job is scheduled');
            Assert.areEqual(
                scheduled.cronTriggerId,
                PW_JobCatalog.schedule('PW_IdentityCleanupJob').cronTriggerId,
                'Scheduling again keeps the same job'
            );
            Assert.areEqual(scheduled.cronTriggerId, cleanupEntry().cronTriggerId, 'The catalog shows the schedule');
            Assert.isNotNull(cleanupEntry().nextFireTime, 'The next run is known');
            Assert.isTrue(scheduled.jobName.startsWith(TEST_PREFIX), 'The test schedules under its own prefix');
            assertBystanderUntouched(before);
            Assert.areEqual(1, PW_JobCatalog.unscheduleAll(), 'One Portwood job is stopped');
            Test.stopTest();
            Assert.isNull(cleanupEntry().cronTriggerId, 'Nothing is scheduled after unscheduling');
            assertBystanderUntouched(before);
            System.abortJob(before.Id);
        }
    }

    private static String runnerClassOf(Id cronTriggerId) {
        List<AsyncApexJob> jobs = [
            SELECT ApexClass.Name
            FROM AsyncApexJob
            WHERE CronTriggerId = :cronTriggerId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return jobs.isEmpty() ? null : jobs[0].ApexClass.Name;
    }

    private static void assertScheduledThroughRunner(String className, Map<String, String> cronByClass) {
        PW_JobCatalog.Entry scheduled = PW_JobCatalog.schedule(className);
        List<CronTrigger> found = [
            SELECT CronExpression, CronJobDetail.Name
            FROM CronTrigger
            WHERE Id = :scheduled.cronTriggerId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, found.size(), className + ' is scheduled');
        Assert.areEqual(TEST_PREFIX + className, found[0].CronJobDetail.Name, 'Under the prefix and class');
        Assert.areEqual(cronByClass.get(className), found[0].CronExpression, 'On its own schedule');
        Assert.areEqual(
            'PW_ScheduledWork',
            runnerClassOf(scheduled.cronTriggerId),
            className + ' runs through PW_ScheduledWork'
        );
    }

    @IsTest
    static void schedulesEveryJobThroughTheOneRunner() {
        System.runAs(runner()) {
            Test.startTest();
            useTestPrefix();
            Map<String, String> cronByClass = new Map<String, String>();
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                cronByClass.put(entry.className, entry.cronExpression);
            }
            Assert.areEqual(
                new PW_IdentityCleanupJob().cronExpression(),
                cronByClass.get('PW_IdentityCleanupJob'),
                'A converted job is in the catalog'
            );
            Assert.areEqual(
                new PW_HoursRollupJob().cronExpression(),
                cronByClass.get('PW_HoursRollupJob'),
                'A job not yet converted is in the catalog'
            );
            assertScheduledThroughRunner('PW_IdentityCleanupJob', cronByClass);
            assertScheduledThroughRunner('PW_HoursRollupJob', cronByClass);
            Assert.areEqual(2, PW_JobCatalog.unscheduleAll(), 'Both test jobs are stopped');
            Test.stopTest();
        }
    }

    @IsTest
    static void leavesTheOrgsOwnJobsAlone() {
        System.runAs(runner()) {
            Test.startTest();
            CronTrigger before = scheduleBystander();
            useTestPrefix();
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                Assert.isNull(entry.cronTriggerId, entry.jobName + ' sees no job of the org');
                Assert.isTrue(entry.jobName.startsWith(TEST_PREFIX), 'Entries carry the test prefix');
            }
            assertBystanderUntouched(before);
            Assert.areEqual(0, PW_JobCatalog.unscheduleAll(), 'The test stops no job it did not make');
            assertBystanderUntouched(before);
            Test.stopTest();
            assertBystanderUntouched(before);
            System.abortJob(before.Id);
        }
    }

    @IsTest
    static void refusesClassesOutsideTheCatalog() {
        System.runAs(runner()) {
            useTestPrefix();
            for (String className : new List<String>{ 'PW_MagicLinkEmailJob', 'PW_NoSuchJob', 'PW_JobCatalog' }) {
                try {
                    PW_JobCatalog.schedule(className);
                    Assert.fail(className + ' must be refused');
                } catch (PW_Exception error) {
                    Assert.isTrue(error.getMessage().contains(className), 'The message names the class');
                }
            }
        }
    }

    @IsTest
    static void finalizerLogsUnhandledExceptions() {
        System.runAs(runner()) {
            Test.startTest();
            new PW_JobFinalizer('PW_TestJob').execute(new FakeContext(System.ParentJobResult.UNHANDLED_EXCEPTION));
            new PW_JobFinalizer('PW_TestJob').execute(new FakeContext(System.ParentJobResult.SUCCESS));
            Test.stopTest();
            List<PW_Error_Log__c> logs = [
                SELECT PW_Source__c, PW_Message__c
                FROM PW_Error_Log__c
                WITH SYSTEM_MODE
                LIMIT 10
            ];
            Assert.areEqual(1, logs.size(), 'Only the failed job is logged');
            Assert.areEqual('PW_TestJob', logs[0].PW_Source__c, 'The job name is the source');
            Assert.areEqual('Job failed', logs[0].PW_Message__c, 'The job error is logged');
        }
    }

    /**
     * A job the org scheduled under the real prefix; the catalog never lists or stops it.
     */
    private class Bystander implements Schedulable {
        /**
         * Does nothing; the test only checks that it stays scheduled.
         * @param context the scheduler context
         */
        public void execute(SchedulableContext context) {
            return;
        }
    }

    /**
     * A finalizer context with a chosen result.
     */
    private class FakeContext implements System.FinalizerContext {
        private final System.ParentJobResult result;

        private FakeContext(System.ParentJobResult result) {
            this.result = result;
        }

        /**
         * Gives the job Id.
         * @return no job Id
         */
        public Id getAsyncApexJobId() {
            return null;
        }

        /**
         * Gives the request Id.
         * @return a fixed request Id
         */
        public String getRequestId() {
            return 'request';
        }

        /**
         * Gives the job result.
         * @return the chosen result
         */
        public System.ParentJobResult getResult() {
            return result;
        }

        /**
         * Gives the job error.
         * @return a job error
         */
        public Exception getException() {
            return new PW_Exception('Job failed');
        }
    }
}
