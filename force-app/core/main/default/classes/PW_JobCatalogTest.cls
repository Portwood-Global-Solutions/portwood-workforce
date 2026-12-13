/**
 * Tests for PW_JobCatalog and PW_JobFinalizer.
 */
@IsTest(testFor='ApexClass:PW_JobCatalog, ApexClass:PW_JobFinalizer')
private class PW_JobCatalogTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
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
            PW_JobCatalog.Entry entry = cleanupEntry();
            Assert.isNotNull(entry, 'The identity clean-up job is in the catalog');
            Assert.areEqual(
                PW_JobCatalog.NAME_PREFIX + 'PW_IdentityCleanupJob',
                entry.jobName,
                'Job names carry the prefix'
            );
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
            PW_JobCatalog.Entry scheduled = PW_JobCatalog.schedule('pw_identitycleanupjob');
            Assert.isNotNull(scheduled.cronTriggerId, 'The job is scheduled');
            Assert.areEqual(
                scheduled.cronTriggerId,
                PW_JobCatalog.schedule('PW_IdentityCleanupJob').cronTriggerId,
                'Scheduling again keeps the same job'
            );
            Assert.areEqual(scheduled.cronTriggerId, cleanupEntry().cronTriggerId, 'The catalog shows the schedule');
            Assert.isNotNull(cleanupEntry().nextFireTime, 'The next run is known');
            Assert.areEqual(1, PW_JobCatalog.unscheduleAll(), 'One Portwood job is stopped');
            Test.stopTest();
            Assert.isNull(cleanupEntry().cronTriggerId, 'Nothing is scheduled after unscheduling');
        }
    }

    @IsTest
    static void refusesClassesOutsideTheCatalog() {
        System.runAs(runner()) {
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
