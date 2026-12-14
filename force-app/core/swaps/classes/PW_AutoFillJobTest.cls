@IsTest(
    testFor='ApexClass:PW_AutoFillJob, ApexClass:PW_SwapsCoverageBatch, ApexClass:PW_SwapsCoverageWaves, ApexClass:PW_SwapsCoverageSettings, ApexClass:PW_SwapsCoverageSelector'
)
private class PW_AutoFillJobTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static void turnOn(Boolean enabled) {
        PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
            PW_Auto_Fill_Enabled__c = enabled,
            PW_Auto_Fill_Hours__c = 72,
            PW_Coverage_Wave_Size__c = 4
        );
    }

    // Open shifts inside the next 72 hours, and Active volunteers to offer them to.
    private static List<PW_Shift__c> openShiftsSoon(Integer count, Integer people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            Datetime startsAt = Datetime.now().addHours(24).addMinutes(index * 30);
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Shift__c.PW_Start__c => startsAt,
                    PW_Shift__c.PW_End__c => startsAt.addMinutes(30),
                    PW_Shift__c.PW_Capacity__c => 2
                }
            );
        }
        PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(people);
        return PW_TestDataFactoryScheduling.shift().insertRows(rows);
    }

    private static Integer shiftsOffered() {
        Set<String> about = new Set<String>();
        for (PW_Message__c offer : [
            SELECT PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE PW_Template_Name__c = :PW_SwapsCoverageWaves.OFFER_TEMPLATE
            WITH SYSTEM_MODE
        ]) {
            about.add(offer.PW_Related_Record_Id__c);
        }
        return about.size();
    }

    @IsTest
    static void aBatchOfFiftyShiftsStaysWithinBudget() {
        System.runAs(coordinator()) {
            turnOn(true);
            List<PW_Shift__c> scope = openShiftsSoon(50, 100);
            Test.startTest();
            new PW_AutoFillJob().execute((Database.BatchableContext) null, scope);
            Integer queries = Limits.getQueries();
            Integer saves = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 14, 'At most 14 queries, used ' + queries);
            Assert.isTrue(saves <= 2, 'At most 2 saves, used ' + saves);
            Assert.isTrue(cpu <= 10000, 'At most 10000 ms of CPU, used ' + cpu);
            Assert.areEqual(50, shiftsOffered(), 'Every shift has an open shift offer');
        }
    }

    @IsTest
    static void runsAsABatchJobEachNightWhileOn() {
        System.runAs(coordinator()) {
            turnOn(true);
            openShiftsSoon(3, 10);
            PW_AutoFillJob job = new PW_AutoFillJob();
            Assert.areEqual('0 0 18 * * ?', job.cronExpression(), 'Nightly at 18:00');
            Test.startTest();
            Database.executeBatch(job, PW_SwapsCoverageSettings.batchSize());
            Test.stopTest();
            Assert.areEqual(3, shiftsOffered(), 'Each open shift was offered');
        }
    }

    @IsTest
    static void doesNothingWhileTurnedOff() {
        System.runAs(coordinator()) {
            turnOn(false);
            List<PW_Shift__c> scope = openShiftsSoon(2, 5);
            Test.startTest();
            new PW_AutoFillJob().execute((SchedulableContext) null);
            new PW_AutoFillJob().execute((Database.BatchableContext) null, scope);
            Test.stopTest();
            Assert.areEqual(0, shiftsOffered(), 'No offer while auto-fill is off');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'PW_AutoFillJob' WITH SYSTEM_MODE],
                'No batch was started'
            );
        }
    }

    @IsTest
    static void warnsOnlyWhenABatchFailed() {
        System.runAs(coordinator()) {
            Assert.isTrue(PW_SwapsCoverageSettings.warnIfFailed('PW_AutoFillJob', 2, 5), 'Two failed batches');
            Assert.isFalse(PW_SwapsCoverageSettings.warnIfFailed('PW_AutoFillJob', 0, 5), 'None failed');
        }
    }
}
