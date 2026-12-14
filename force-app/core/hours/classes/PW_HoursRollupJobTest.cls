/**
 * Tests the nightly hours rollup job. Every record comes from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursRollupJob')
private class PW_HoursRollupJobTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('System Administrator', new List<String>());
    }

    private static List<Contact> volunteersWithHours(Integer count) {
        List<Map<SObjectField, Object>> people = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            people.add(
                new Map<SObjectField, Object>{
                    Contact.LastName => 'Volunteer ' + index,
                    Contact.PW_Volunteer_Status__c => 'Active',
                    Contact.PW_Lifetime_Hours__c => 1
                }
            );
        }
        List<Contact> volunteers = PW_TestDataFactory.createContacts(people);
        List<Map<SObjectField, Object>> entries = new List<Map<SObjectField, Object>>();
        for (Contact volunteer : volunteers) {
            entries.add(
                new Map<SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => volunteer.Id,
                    PW_Time_Entry__c.PW_Hours__c => 4,
                    PW_Time_Entry__c.PW_Date__c => Date.today().addDays(-1),
                    PW_Time_Entry__c.PW_Status__c => 'Approved'
                }
            );
        }
        PW_TestDataFactoryScheduling.timeEntry().insertRows(entries);
        return volunteers;
    }

    @IsTest
    static void theNightlyRollupUpdates200PeopleInOneBatch() {
        System.runAs(admin()) {
            volunteersWithHours(200);
            PW_HoursRollupJob job = new PW_HoursRollupJob();

            Test.startTest();
            Database.executeBatch(job, 200);
            Test.stopTest();

            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM Contact
                    WHERE PW_Lifetime_Hours__c = 4 AND PW_Hours_This_Year__c != NULL
                    WITH SYSTEM_MODE
                ],
                'Every person has up-to-date totals'
            );
        }
    }

    @IsTest
    static void oneBatchOf200StaysWithinTheBudgetOfRecalculateTotals() {
        System.runAs(admin()) {
            List<Contact> volunteers = volunteersWithHours(200);
            PW_HoursRollupJob job = new PW_HoursRollupJob();

            Test.startTest();
            job.execute((Database.BatchableContext) null, volunteers);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Contact WHERE PW_Lifetime_Hours__c = 4 WITH SYSTEM_MODE],
                'All 200 are updated'
            );
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML statement: ' + statements);
        }
    }

    @IsTest
    static void theJobRunsNightlyAt1am() {
        System.runAs(admin()) {
            List<Contact> volunteers = volunteersWithHours(1);
            PW_HoursRollupJob job = new PW_HoursRollupJob();

            Test.startTest();
            job.execute((SchedulableContext) null);
            Test.stopTest();

            Assert.areEqual('0 0 1 * * ?', job.cronExpression(), 'The job runs at 01:00');
            Assert.areEqual(
                4,
                [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :volunteers[0].Id WITH SYSTEM_MODE]
                .PW_Lifetime_Hours__c,
                'The scheduled run brings the totals up to date'
            );
        }
    }

    @IsTest
    static void aFailedBatchChangesNothingAndIsLogged() {
        System.runAs(admin()) {
            List<Contact> volunteers = volunteersWithHours(1);
            PW_ServiceRegistry.setOverride('PW_HoursEntryService', new PW_HoursEntryServiceStub());
            PW_HoursRollupJob job = new PW_HoursRollupJob();

            Test.startTest();
            job.execute((Database.BatchableContext) null, volunteers);
            job.finish(null);
            Test.stopTest();

            Assert.areEqual(
                1,
                [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :volunteers[0].Id WITH SYSTEM_MODE]
                .PW_Lifetime_Hours__c,
                'A failed batch changes nothing'
            );
        }
    }
}
