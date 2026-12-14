/**
 * Tests for PW_ShiftGenerationJob: it is a nightly catalog job, its batch extends active patterns
 * the coordinator owns, and markGenerated writes only what it is given.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationJob')
private class PW_ShiftGenerationJobTest {
    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static List<PW_Shift_Pattern__c> patterns(Integer count) {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        return PW_TestDataFactoryScheduling.shiftPattern()
            .put('PW_Role__c', role.Id)
            .put('PW_Starts_On__c', Date.today().addDays(1))
            .put('PW_Generate_Weeks_Ahead__c', 2)
            .insertMany(count);
    }

    @IsTest
    static void runsNightlyFromTheJobCatalog() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ShiftGenerationJob job = new PW_ShiftGenerationJob();
            Assert.areEqual('0 30 0 * * ?', job.cronExpression(), 'Nightly at 00:30');
            Set<String> catalog = new Set<String>();
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                catalog.add(entry.className);
            }
            Assert.isTrue(catalog.contains('PW_ShiftGenerationJob'), 'Listed in the job catalog');
        }
    }

    @IsTest
    static void theNightlyBatchExtendsFiftyPatterns() {
        System.runAs(coordinator()) {
            List<PW_Shift_Pattern__c> active = patterns(PW_ShiftGenerationJob.BATCH_SIZE);

            Test.startTest();
            new PW_ShiftGenerationJob().execute((SchedulableContext) null);
            Test.stopTest();

            Assert.areEqual(
                2 * active.size(),
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c IN :active WITH SYSTEM_MODE],
                'Two weeks of shifts for each pattern'
            );
            Assert.areEqual(
                active.size(),
                [SELECT COUNT() FROM PW_Shift_Pattern__c WHERE PW_Generated_Through__c != NULL WITH SYSTEM_MODE],
                'Each pattern records how far it made shifts'
            );
        }
    }

    @IsTest
    static void markGeneratedWritesOnlyWhatItIsGiven() {
        System.runAs(coordinator()) {
            List<PW_Shift_Pattern__c> rows = patterns(2);
            Date through = Date.today().addDays(20);

            Test.startTest();
            PW_ShiftGenerationJob.markGenerated(new Map<Id, Date>());
            Integer statementsForNothing = Limits.getDmlStatements();
            PW_ShiftGenerationJob.markGenerated(new Map<Id, Date>{ rows[0].Id => through });
            Test.stopTest();

            Assert.areEqual(0, statementsForNothing, 'Nothing to write, no DML');
            Map<Id, PW_Shift_Pattern__c> saved = new Map<Id, PW_Shift_Pattern__c>(
                [SELECT PW_Generated_Through__c FROM PW_Shift_Pattern__c WHERE Id IN :rows WITH SYSTEM_MODE]
            );
            Assert.areEqual(through, saved.get(rows[0].Id).PW_Generated_Through__c, 'The given pattern');
            Assert.isNull(saved.get(rows[1].Id).PW_Generated_Through__c, 'Not the other');
        }
    }

    @IsTest
    static void aFailedBatchIsLogged() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            AsyncApexJob failed = (AsyncApexJob) JSON.deserialize(
                '{"NumberOfErrors": 2, "ExtendedStatus": "First error: locked row"}',
                AsyncApexJob.class
            );

            Test.startTest();
            PW_ShiftGenerationJob.logFailures(new List<AsyncApexJob>{ failed });
            Test.stopTest();

            List<PW_Error_Log__c> logs = [
                SELECT PW_Source__c, PW_Message__c
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_ShiftGenerationJob'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, logs.size(), 'One log');
            Assert.isTrue(logs[0].PW_Message__c.startsWith('2 batches failed'), 'Says how many batches failed');
        }
    }
}
