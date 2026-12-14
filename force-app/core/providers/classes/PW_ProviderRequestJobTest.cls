/**
 * Tests for PW_ProviderRequestJob and retryProviderRequests: the hourly job wakes requests still
 * unsent after 15 minutes by adding a Send Attempt, never publishes, leaves sent and newer ones
 * alone, keeps trying past 5 attempts, and logs a request once, at its fifth attempt.
 */
@IsTest(testFor='ApexClass:PW_ProviderRequestJob, ApexClass:PW_ProviderSlotsRequestsService')
private class PW_ProviderRequestJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_Provider_Outbox__c outbox(String correlationId, Datetime sentOn, Integer attempts) {
        return PW_TestDataFactoryProviderSlots.providerOutbox()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Provider_Outbox__c.PW_Correlation_Id__c => correlationId,
                        PW_Provider_Outbox__c.PW_Record_Id__c => null,
                        PW_Provider_Outbox__c.PW_Sent_On__c => sentOn,
                        PW_Provider_Outbox__c.PW_Attempts__c => attempts
                    }
                }
            )[0];
    }

    private static PW_Provider_Outbox__c reread(Id requestId) {
        return [SELECT PW_Sent_On__c, PW_Attempts__c FROM PW_Provider_Outbox__c WHERE Id = :requestId WITH SYSTEM_MODE];
    }

    // The job runs the way the catalog schedules it: PW_ScheduledWork finds it by name (A50).
    private static void runOnSchedule() {
        new PW_ScheduledWork('PW_ProviderRequestJob').execute((SchedulableContext) null);
    }

    private static Integer warnings() {
        Test.getEventBus().deliver();
        return [
            SELECT COUNT()
            FROM PW_Error_Log__c
            WHERE PW_Source__c = 'PW_ProviderSlotsRequestsSystem' AND PW_Severity__c = :PW_ErrorLog.SEVERITY_WARNING
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void runsHourly() {
        System.runAs(runner()) {
            Assert.areEqual('0 20 * * * ?', new PW_ProviderRequestJob().cronExpression(), 'Hourly');
            Assert.areEqual(15, PW_ProviderRequestJob.WAIT_MINUTES, 'Waits 15 minutes for the change event');
        }
    }

    @IsTest
    static void wakesWhatTheTriggerMissedAndPublishesNothing() {
        System.runAs(runner()) {
            // The change-event trigger is off here, as if Change Data Capture were off for the outbox, so
            // only the job's own work shows.
            PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
            Datetime anHourAgo = Datetime.now().addHours(-1);
            PW_Provider_Outbox__c missed = outbox('q2q2q2q2q2q2q2q2q2q2q2q2q2q2q2q2', null, 0);
            PW_Provider_Outbox__c alreadySent = outbox('q3q3q3q3q3q3q3q3q3q3q3q3q3q3q3q3', anHourAgo, 0);
            PW_Provider_Outbox__c stuck = outbox('q4q4q4q4q4q4q4q4q4q4q4q4q4q4q4q4', null, 4);
            PW_Provider_Outbox__c fresh = outbox('q5q5q5q5q5q5q5q5q5q5q5q5q5q5q5q5', null, 0);
            for (PW_Provider_Outbox__c old : new List<PW_Provider_Outbox__c>{ missed, alreadySent, stuck }) {
                Test.setCreatedDate(old.Id, Datetime.now().addMinutes(-90));
            }

            Test.startTest();
            runOnSchedule();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(5, reread(stuck.Id).PW_Attempts__c, 'Its fifth attempt');
            Assert.areEqual(1, warnings(), 'The fifth attempt is logged');
            runOnSchedule();

            Assert.areEqual(2, reread(missed.Id).PW_Attempts__c, 'The missed one gets an attempt each hour');
            Assert.isNull(reread(missed.Id).PW_Sent_On__c, 'The job itself sends nothing');
            Assert.isTrue(PW_ProviderSlotsRequestsSystem.lastPublished.isEmpty(), 'And publishes nothing');
            Assert.areEqual(anHourAgo, reread(alreadySent.Id).PW_Sent_On__c, 'The sent one is unchanged');
            Assert.areEqual(0, reread(alreadySent.Id).PW_Attempts__c, 'And not touched');
            Assert.areEqual(6, reread(stuck.Id).PW_Attempts__c, 'It keeps trying after 5');
            Assert.areEqual(0, reread(fresh.Id).PW_Attempts__c, 'A new one waits for its change event');
            Assert.isTrue(queries <= 1, 'At most 1 SOQL: ' + queries);
            Assert.isTrue(statements <= 2, 'At most 2 DML: ' + statements);
            Assert.areEqual(1, warnings(), 'Logged only once, at its fifth attempt');
        }
    }

    @IsTest
    static void isAScheduledJobNotASchedulable() {
        System.runAs(runner()) {
            Object job = new PW_ProviderRequestJob();
            Assert.isTrue(job instanceof PW_ScheduledJob, 'The job implements PW_ScheduledJob');
            Assert.isFalse(job instanceof Schedulable, 'Only PW_ScheduledWork is Schedulable');
        }
    }

    @IsTest
    static void sendAttemptsStopGrowingAtTheLargestValue() {
        System.runAs(runner()) {
            PW_Provider_Outbox__c old = outbox('q7q7q7q7q7q7q7q7q7q7q7q7q7q7q7q7', null, 999);
            Test.setCreatedDate(old.Id, Datetime.now().addMinutes(-20));
            Assert.areEqual(1, new PW_ProviderSlotsRequestsService().retryProviderRequests(15), 'Still woken');
            Assert.areEqual(999, reread(old.Id).PW_Attempts__c, 'Send Attempts fits its field');
        }
    }

    @IsTest
    static void theWaitStaysWithinItsRange() {
        System.runAs(runner()) {
            PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
            PW_Provider_Outbox__c twentyMinutes = outbox('q6q6q6q6q6q6q6q6q6q6q6q6q6q6q6q6', null, 0);
            Test.setCreatedDate(twentyMinutes.Id, Datetime.now().addMinutes(-20));
            PW_IProviderSlotsRequestsService service = new PW_ProviderSlotsRequestsService();
            Assert.areEqual(0, service.retryProviderRequests(60), 'Not an hour old yet');
            Assert.areEqual(1, service.retryProviderRequests(1), 'A wait under 15 minutes counts as 15');
            Assert.areEqual(0, service.retryProviderRequests(100000), 'A wait over a day counts as a day');
            Assert.areEqual(1, service.retryProviderRequests(null), 'No wait counts as 15 minutes');
            Assert.areEqual(2, reread(twentyMinutes.Id).PW_Attempts__c, 'Two attempts');
            Assert.areEqual(0, warnings(), 'Nothing logged');
        }
    }
}
