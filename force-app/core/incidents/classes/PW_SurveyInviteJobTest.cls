/**
 * Tests for the hourly survey invite job (card INC-002): 200 people in one run within the budget,
 * and the schedule handing the work to its queueable.
 */
@IsTest(testFor='ApexClass:PW_SurveyInviteJob')
private class PW_SurveyInviteJobTest {
    @IsTest
    static void oneRunInvitesTwoHundredPeopleWithinTheBudget() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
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
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            new PW_SurveyInviteJob.Run().execute(null);
            queries = Limits.getQueries() - queries;
            writes = Limits.getDmlStatements() - writes;
            cpu = Limits.getCpuTime() - cpu;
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
}
