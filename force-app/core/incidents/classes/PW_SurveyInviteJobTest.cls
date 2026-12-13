/**
 * Tests for the hourly survey invite job (card INC-002): 200 people in one run within the budget,
 * the next run queued while invites are left (at most 10 runs an hour), and the schedule handing
 * the work to its queueable.
 */
@IsTest(testFor='ApexClass:PW_SurveyInviteJob, ApexClass:PW_IncidentsSurveysInvites')
private class PW_SurveyInviteJobTest {
    @IsTest
    static void oneRunInvitesTwoHundredPeopleWithinTheBudget() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            twoHundredCameToAShift();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            new PW_SurveyInviteJob.Run().execute(null);
            queries = Limits.getQueries() - queries;
            writes = Limits.getDmlStatements() - writes;
            cpu = Limits.getCpuTime() - cpu;
            Assert.areEqual(1, Limits.getQueueableJobs(), 'A full run queues the next one');
            Test.stopTest();
            Assert.isTrue(queries <= 4 && writes <= 1, 'Within 4 SOQL and 1 DML: ' + queries + ', ' + writes);
            Assert.isTrue(cpu <= 5000, 'Within 5000 ms of CPU: ' + cpu);
            Assert.areEqual(200, PW_IncidentsSafetyTestSupport.sends.all.size(), 'One invite each');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Survey_Sent_On__c != NULL WITH SYSTEM_MODE],
                'Each assignment is stamped'
            );
        }
    }

    @IsTest
    static void theScheduleQueuesTheInvites() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_SurveyInviteJob job = new PW_SurveyInviteJob();
            Test.startTest();
            job.execute(null);
            Test.stopTest();
            Assert.areEqual('0 10 * * * ?', job.cronExpression(), 'Ten past every hour');
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM AsyncApexJob
                    WHERE JobType = 'Queueable' AND ApexClass.Name = 'PW_SurveyInviteJob'
                    WITH SYSTEM_MODE
                ],
                'The invites run as a queueable job'
            );
        }
    }

    @IsTest
    static void theTenthRunOfAnHourQueuesNoMore() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            twoHundredCameToAShift();
            Test.startTest();
            new PW_SurveyInviteJob.Run(PW_SurveyInviteJob.MAX_RUNS).execute(null);
            Assert.isTrue(PW_IncidentsSurveysInvites.invitesLeft(), 'The run was full');
            Assert.areEqual(0, Limits.getQueueableJobs(), 'but the tenth run of the hour queues no more');
            Test.stopTest();
            Assert.areEqual(200, PW_IncidentsSafetyTestSupport.sends.all.size(), 'One invite each');
        }
    }

    @IsTest
    static void aShortRunQueuesNoMore() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            PW_ServiceRegistry.setOverride('PW_MessagingSendsService', PW_IncidentsSafetyTestSupport.sends);
            Test.startTest();
            new PW_SurveyInviteJob.Run().execute(null);
            Assert.areEqual(0, Limits.getQueueableJobs(), 'Nothing left, so no next run');
            Test.stopTest();
        }
    }

    // 200 people completed a shift that ended half an hour ago; Messaging is a double.
    private static void twoHundredCameToAShift() {
        List<Contact> people = PW_TestDataFactory.contact().insertMany(200);
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withStart(Datetime.now().addHours(-3))
            .withEnd(Datetime.now().addMinutes(-30))
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Completed'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', PW_IncidentsSafetyTestSupport.sends);
    }
}
