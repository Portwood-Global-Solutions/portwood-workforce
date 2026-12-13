/**
 * Tests for PW_RecognitionJob (REC-001): the nightly award pass over volunteers.
 */
@IsTest(testFor='ApexClass:PW_RecognitionJob')
private class PW_RecognitionJobTest {
    @IsTest
    static void oneBatchGivesFiveYearBadgesTo200VolunteersWithinBudget() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_Badge__c fiveYears = PW_TestDataFactoryRecognition.badge()
                .put('Name', 'Five Years')
                .put('PW_Active__c', true)
                .insertOne();
            PW_TestDataFactoryRecognition.milestone()
                .put('Name', 'Five Years')
                .put('PW_Milestone_Type__c', 'Years')
                .put('PW_Threshold__c', 5)
                .put('PW_Badge__c', fiveYears.Id)
                .put('PW_Active__c', true)
                .insertOne();
            List<Contact> people = PW_TestDataFactory.contact()
                .put('PW_Volunteer_Since__c', Date.today().addYears(-5))
                .insertMany(200);
            PW_RecognitionAwardsDoubles.installHours(new PW_RecognitionAwardsDoubles.Hours());
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();
            PW_RecognitionJob job = new PW_RecognitionJob();

            Test.startTest();
            job.execute((Database.BatchableContext) null, people);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Volunteer_Badge__c
                    WHERE PW_Badge__c = :fiveYears.Id AND PW_Earned_On__c = TODAY
                ],
                'Each volunteer earned Five Years today'
            );
            Assert.areEqual(200, sender.sent.size(), 'A thank-you each');
            Assert.isTrue(queries <= 6, 'At most 6 queries, was ' + queries);
            Assert.isTrue(statements <= 4, 'At most 4 DML statements, was ' + statements);
            Assert.isTrue(cpu <= 3000, 'At most 3000 ms CPU, was ' + cpu);
        }
    }

    @IsTest
    static void runsNightlyAsABatchOverVolunteers() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_TestDataFactory.contact().put('PW_Volunteer_Since__c', Date.today().addYears(-1)).insertOne();
            PW_TestDataFactory.contact().insertOne();
            PW_RecognitionAwardsDoubles.installHours(new PW_RecognitionAwardsDoubles.Hours());
            PW_RecognitionAwardsDoubles.installSender();
            PW_RecognitionJob job = new PW_RecognitionJob();

            Test.startTest();
            Database.QueryLocatorIterator volunteers = job.start(null).iterator();
            Integer counted = 0;
            while (volunteers.hasNext()) {
                volunteers.next();
                counted++;
            }
            job.execute((SchedulableContext) null);
            job.finish(null);
            Test.stopTest();

            Assert.areEqual('0 0 3 * * ?', job.cronExpression(), 'Every night at 03:00');
            Assert.areEqual(1, counted, 'Only people with Volunteer Since');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'BatchApex' AND ApexClass.Name = 'PW_RecognitionJob'],
                'The schedule starts one batch'
            );
        }
    }
}
