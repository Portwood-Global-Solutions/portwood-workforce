@IsTest(
    testFor='ApexClass:PW_CoverageWaveJob, ApexClass:PW_SwapsCoverageBatch, ApexClass:PW_SwapsCoverageWaves, ApexClass:PW_SwapsCoverageSettings, ApexClass:PW_SwapsCoverageSystem'
)
private class PW_CoverageWaveJobTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    // Open requests on as many shifts two days out, each waiting since its first wave two hours ago,
    // and the given number of Active volunteers.
    private static void waitingRequests(Integer count, Integer people) {
        List<Map<SObjectField, Object>> shiftRows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            Datetime startsAt = Datetime.now().addDays(2).addHours(index);
            shiftRows.add(
                new Map<SObjectField, Object>{
                    PW_Shift__c.PW_Start__c => startsAt,
                    PW_Shift__c.PW_End__c => startsAt.addHours(1),
                    PW_Shift__c.PW_Capacity__c => 3
                }
            );
        }
        List<Map<SObjectField, Object>> requestRows = new List<Map<SObjectField, Object>>();
        for (PW_Shift__c shift : PW_TestDataFactoryScheduling.shift().insertRows(shiftRows)) {
            requestRows.add(
                new Map<SObjectField, Object>{
                    PW_Coverage_Request__c.PW_Shift__c => shift.Id,
                    PW_Coverage_Request__c.PW_Status__c => 'Open',
                    PW_Coverage_Request__c.PW_Spots_Needed__c => 1,
                    PW_Coverage_Request__c.PW_Waves_Sent__c => 1,
                    PW_Coverage_Request__c.PW_Last_Wave_At__c => Datetime.now().addHours(-2)
                }
            );
        }
        PW_TestDataFactoryScheduling.coverageRequest().insertRows(requestRows);
        PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(people);
    }

    private static Integer requestsWaved() {
        return [SELECT COUNT() FROM PW_Coverage_Request__c WHERE PW_Waves_Sent__c = 2 WITH SYSTEM_MODE];
    }

    @IsTest
    static void aBatchOfFiftyRequestsScoresThemAllInOneCallWithinBudget() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
                PW_Coverage_Wave_Size__c = 4,
                PW_Coverage_Wave_Minutes__c = 60
            );
            waitingRequests(50, 400);
            List<PW_Coverage_Request__c> scope = [SELECT Id FROM PW_Coverage_Request__c WITH SYSTEM_MODE];
            Assert.areEqual(50, PW_SwapsCoverageSettings.batchSize(), 'Four people a wave fits 50 requests a batch');

            Test.startTest();
            new PW_CoverageWaveJob().execute((Database.BatchableContext) null, scope);
            Integer queries = Limits.getQueries();
            Integer saves = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 14, 'At most 14 queries, used ' + queries);
            Assert.isTrue(saves <= 2, 'At most 2 saves, used ' + saves);
            Assert.isTrue(cpu <= 10000, 'At most 10000 ms of CPU, used ' + cpu);
            Assert.areEqual(50, requestsWaved(), 'Every request got its next wave');
        }
    }

    @IsTest
    static void runsAsABatchJobAndLogsNothingWhenEveryBatchWorks() {
        System.runAs(coordinator()) {
            waitingRequests(3, 20);
            Test.startTest();
            Database.executeBatch(new PW_CoverageWaveJob(), PW_SwapsCoverageSettings.batchSize());
            Test.stopTest();
            Assert.areEqual(3, requestsWaved(), 'The batch sent each request its next wave');
        }
    }

    @IsTest
    static void theHourlyScheduleAddsOneRunHalfAnHourLater() {
        System.runAs(coordinator()) {
            PW_CoverageWaveJob job = new PW_CoverageWaveJob();
            Assert.areEqual('0 0 * * * ?', job.cronExpression(), 'Top of every hour');
            Test.startTest();
            job.execute((SchedulableContext) null);
            job.execute((SchedulableContext) null);
            Test.stopTest();
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM CronTrigger
                    WHERE CronJobDetail.Name = :PW_CoverageWaveJob.HALF_HOUR_NAME
                    WITH SYSTEM_MODE
                ],
                'One run at half past, never two'
            );
        }
    }

    @IsTest
    static void aRequestWaitsWhileItsWaveWouldPassTwoHundredEmails() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(PW_Coverage_Wave_Size__c = 150);
            waitingRequests(2, 160);
            Assert.areEqual(1, PW_SwapsCoverageSettings.batchSize(), '150 a wave means one request a batch');
            Test.startTest();
            Integer waves = new PW_SwapsCoverageService().sendCoverageWaves(Datetime.now());
            Test.stopTest();
            Assert.areEqual(1, waves, 'Only one wave fits one batch');
            Assert.areEqual(1, requestsWaved(), 'The other request stays due for the next run');
        }
    }

    @IsTest
    static void wavesStillGoOutForAShiftThePortalHides() {
        System.runAs(coordinator()) {
            Id hiddenProgram = PW_TestDataFactoryPrograms.program().put('PW_Show_On_Portal__c', false).insertOne().Id;
            Id hiddenRole = PW_TestDataFactoryPrograms.role()
                .withProgram(hiddenProgram)
                .put('PW_Visibility__c', 'Invite Only')
                .insertOne()
                .Id;
            Datetime startsAt = Datetime.now().addDays(2);
            Id shiftId = PW_TestDataFactoryScheduling.shift()
                .withRole(hiddenRole)
                .withStart(startsAt)
                .withEnd(startsAt.addHours(1))
                .withCapacity(3)
                .insertOne()
                .Id;
            PW_TestDataFactoryScheduling.coverageRequest()
                .withShift(shiftId)
                .put('PW_Status__c', 'Open')
                .put('PW_Spots_Needed__c', 1)
                .put('PW_Waves_Sent__c', 1)
                .put('PW_Last_Wave_At__c', Datetime.now().addHours(-2))
                .insertOne();
            PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(5);

            Test.startTest();
            Integer waves = new PW_SwapsCoverageService().sendCoverageWaves(Datetime.now());
            Test.stopTest();

            Assert.areEqual(
                1,
                waves,
                'A coordinator asked for cover, so the wave goes even though the portal hides it'
            );
            Assert.areEqual(1, requestsWaved(), 'Waves Sent 2');
        }
    }
}
