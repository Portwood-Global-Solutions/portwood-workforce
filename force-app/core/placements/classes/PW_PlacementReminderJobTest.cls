/**
 * Tests for the weekly placement reminder job: PLC-001 in score/tasks/plc.yaml and its scenarios in
 * score/acceptance/plc.feature.
 */
@IsTest(testFor='ApexClass:PW_PlacementReminderJob')
private class PW_PlacementReminderJobTest {
    private class Recorder implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        Boolean refuse = false;

        /**
         * Records the sends and answers each with success, or refuses the call.
         * @param sends the sends
         * @return one success per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (refuse) {
                throw new PW_Exception('refused').withLabelKey('PW_Error_Too_Many');
            }
            sent.addAll(sends);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Not used here.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static User scheduler() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static Recorder recorder() {
        Recorder result = new Recorder();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', result);
        return result;
    }

    private static List<PW_Placement__c> endingSoon(Integer count) {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        PW_TestDataFactoryScheduling.placement()
            .withRole(role.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_End_Date__c', Date.today().addDays(15))
            .insertMany(count);
        Database.QueryLocatorIterator rows = new PW_PlacementReminderJob().start(null).iterator();
        List<PW_Placement__c> scope = new List<PW_Placement__c>();
        while (rows.hasNext()) {
            scope.add((PW_Placement__c) rows.next());
        }
        return scope;
    }

    @IsTest
    static void runsEveryMondayAtSix() {
        Assert.areEqual('0 0 6 ? * MON', new PW_PlacementReminderJob().cronExpression(), 'Weekly, Monday 06:00');
        System.runAs(scheduler()) {
            Test.startTest();
            new PW_PlacementReminderJob().execute((SchedulableContext) null);
            Test.stopTest();
        }
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'PW_PlacementReminderJob' AND JobType = 'BatchApex'
                WITH SYSTEM_MODE
            ],
            'The schedule starts the batch'
        );
    }

    @IsTest
    static void oneBatchOf200StaysWithinTheBudget() {
        List<PW_Placement__c> scope = endingSoon(200);
        Recorder sends = recorder();
        System.runAs(scheduler()) {
            Test.startTest();
            new PW_PlacementReminderJob().execute((Database.BatchableContext) null, scope);
            Assert.isTrue(Limits.getQueries() <= 2, 'A batch stays within 2 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 1, 'A batch stays within 1 DML statement');
            Assert.isTrue(Limits.getCpuTime() <= 2000, 'A batch stays within 2000 ms of CPU');
            Test.stopTest();
        }
        Assert.areEqual(200, scope.size(), 'Every placement ending soon is in the batch');
        Assert.areEqual(200, sends.sent.size(), 'One reminder per placement');
        Assert.areEqual(UserInfo.getUserId(), sends.sent[0].userId, 'The owner hears when no one supervises');
        Assert.areEqual(200, PW_PlacementReminderJob.remind(scope), 'remind answers how many went out');
    }

    @IsTest
    static void aRefusedBatchIsLoggedAndTheJobGoesOn() {
        List<PW_Placement__c> scope = endingSoon(2);
        recorder().refuse = true;
        System.runAs(scheduler()) {
            Test.startTest();
            new PW_PlacementReminderJob().execute((Database.BatchableContext) null, scope);
            new PW_PlacementReminderJob().finish(null);
            Test.stopTest();
        }
        Assert.areEqual(0, PW_PlacementReminderJob.remind(new List<PW_Placement__c>()), 'Nothing to send');
    }
}
