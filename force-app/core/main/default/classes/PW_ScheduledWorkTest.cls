/**
 * Tests for PW_ScheduledWork and PW_ScheduledJob: the one runner starts a job by its class name,
 * and a name that is not a Portwood job stops its own schedule.
 */
@IsTest(testFor='ApexClass:PW_ScheduledWork, ApexClass:PW_ScheduledJob')
private class PW_ScheduledWorkTest {
    /** The tests' own job-name prefix, apart from the org's real Portwood: jobs. */
    private static final String TEST_PREFIX = 'Portwood test: ';
    private static final String YEARLY = '0 0 4 1 1 ? 2099';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Integer batchesOf(String className) {
        return [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE JobType = 'BatchApex' AND ApexClass.Name = :className
            WITH SYSTEM_MODE
        ];
    }

    private static Boolean isScheduled(Id triggerId) {
        return [SELECT COUNT() FROM CronTrigger WHERE Id = :triggerId WITH SYSTEM_MODE] == 1;
    }

    @IsTest
    static void startsAConvertedJobByName() {
        System.runAs(runner()) {
            PW_ScheduledWork work = new PW_ScheduledWork('PW_IdentityCleanupJob');
            Assert.areEqual(
                '{"className":"PW_IdentityCleanupJob"}',
                JSON.serialize(work),
                'The scheduled instance holds only the class name'
            );
            Test.startTest();
            work.execute(null);
            Integer batches = batchesOf('PW_IdentityCleanupJob');
            Test.stopTest();
            Assert.areEqual(1, batches, 'start() starts one clean-up batch');
        }
    }

    @IsTest
    static void runsAJobThatIsStillSchedulable() {
        System.runAs(runner()) {
            Test.startTest();
            Id triggerId = System.schedule(
                TEST_PREFIX + 'PW_HoursRollupJob',
                YEARLY,
                new PW_ScheduledWork('PW_HoursRollupJob')
            );
            new PW_ScheduledWork('PW_HoursRollupJob').execute(new FakeContext(triggerId));
            Integer batches = batchesOf('PW_HoursRollupJob');
            Test.stopTest();
            Assert.areEqual(1, batches, 'The job\'s own execute() starts its batch');
            Assert.isTrue(isScheduled(triggerId), 'A job that runs keeps its schedule');
            System.abortJob(triggerId);
        }
    }

    /**
     * Schedules the runner for a name that is not a job, runs it, and checks what is left.
     * Each name runs in its own test, because the platform refuses a new schedule in a transaction
     * that has already aborted one.
     * @param className the name to schedule
     * @return true when the other job is still scheduled at the end
     */
    private static Boolean stopsOnlyItself(String className) {
        Test.startTest();
        Id other = System.schedule(TEST_PREFIX + 'other', YEARLY, new PW_ScheduledWork('PW_IdentityCleanupJob'));
        Id own = System.schedule(TEST_PREFIX + 'missing', YEARLY, new PW_ScheduledWork(className));
        try {
            new PW_ScheduledWork(className).execute(new FakeContext(own));
            Assert.fail(className + ' must fail');
        } catch (PW_ScheduledWork.MissingJobException error) {
            Assert.isTrue(error.getMessage().contains(className), 'The failure names the class');
        }
        Assert.isFalse(isScheduled(own), className + ' stops its own schedule');
        Test.stopTest();
        return isScheduled(other);
    }

    @IsTest
    static void aRemovedJobStopsItsOwnSchedule() {
        System.runAs(runner()) {
            Assert.isTrue(stopsOnlyItself('PW_NoSuchJob'), 'No other job is stopped');
        }
    }

    @IsTest
    static void aClassThatIsNotAJobStopsItsOwnSchedule() {
        System.runAs(runner()) {
            Assert.isTrue(stopsOnlyItself('PW_JobCatalog'), 'No other job is stopped');
        }
    }

    @IsTest
    static void aJobThatIsNotScheduledWorkStopsItsOwnSchedule() {
        System.runAs(runner()) {
            Assert.isTrue(stopsOnlyItself('PW_MagicLinkEmailJob'), 'No other job is stopped');
        }
    }

    @IsTest
    static void aBlankNameStopsItsOwnSchedule() {
        System.runAs(runner()) {
            Assert.isTrue(stopsOnlyItself(''), 'No other job is stopped');
        }
    }

    @IsTest
    static void namesNoOtherPortwoodCode() {
        System.runAs(runner()) {
            List<ApexClass> runners = [
                SELECT Name, Body
                FROM ApexClass
                WHERE NamespacePrefix = NULL AND Name IN ('PW_ScheduledWork', 'PW_ScheduledJob')
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2, runners.size(), 'Both classes are in the org');
            Set<String> allowed = new Set<String>{ 'pw_scheduledwork', 'pw_scheduledjob' };
            for (ApexClass runnerClass : runners) {
                String code = runnerClass.Body
                    .replaceAll('(?s)/\\*.*?\\*/', ' ')
                    .replaceAll('//[^\\n]*', ' ')
                    .replaceAll('\'(?:\\\\.|[^\'\\\\])*\'', '\'\'');
                Matcher names = Pattern.compile('(?i)\\bPW_\\w+').matcher(code);
                while (names.find()) {
                    Assert.isTrue(
                        allowed.contains(names.group().toLowerCase()),
                        runnerClass.Name + ' names ' + names.group()
                    );
                }
                if (runnerClass.Name == 'PW_ScheduledJob') {
                    Assert.isFalse(code.toLowerCase().contains('pw_scheduledwork'), 'PW_ScheduledJob names nothing');
                }
            }
        }
    }

    /**
     * A scheduler context for a chosen CronTrigger.
     */
    private class FakeContext implements SchedulableContext {
        private final Id triggerId;

        private FakeContext(Id triggerId) {
            this.triggerId = triggerId;
        }

        /**
         * Gives the CronTrigger Id.
         * @return the chosen Id
         */
        public Id getTriggerId() {
            return triggerId;
        }
    }
}
