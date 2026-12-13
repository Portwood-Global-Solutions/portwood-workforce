/**
 * Budget tests for the eligibility checks (score/acceptance/elg.feature, ELG-001 @bulk): 200 people
 * against 50 shifts or roles, and the signed-in person against 50 shifts.
 */
@IsTest(
    testFor='ApexClass:PW_EligibilityChecksService, ApexClass:PW_EligibilityChecksSelector, ApexClass:PW_EligibilityFacts'
)
private class PW_EligibilityChecksBulkTest {
    private static PW_IEligibilityChecksService service() {
        return new PW_EligibilityChecksService();
    }

    @IsTest
    static void checks200PeopleAgainst50Shifts() {
        User staff = PW_EligibilityTestData.coordinator();
        PW_EligibilityTestData.peopleOwnerId = staff.Id;
        PW_EligibilityTestData.BulkSetup setup = new PW_EligibilityTestData.BulkSetup(5, 10);
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(staff) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_EligibilityResultDto> results = service().checkEligibility(setup.people, setup.shifts);
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queries = Limits.getQueries();
            Integer rows = Limits.getQueryRows();
            Integer writes = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(10000, results.size(), 'One result per person and shift');
            Assert.isTrue(queries <= 10, 'Within 10 queries, used ' + queries);
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU, used ' + cpu);
            Assert.isTrue(rows <= 20000, 'Within 20000 rows, used ' + rows);
            Assert.isTrue(
                results[0].eligible,
                'The first person has everything: ' + PW_EligibilityTestData.codes(results[0])
            );
            Assert.areEqual(
                new List<String>{ 'MissingWaiver' },
                PW_EligibilityTestData.codes(results[results.size() - 1]),
                'The last person lacks only the waiver'
            );
        }
    }

    @IsTest
    static void checks200PeopleAgainst50Roles() {
        PW_EligibilityTestData.BulkSetup setup = new PW_EligibilityTestData.BulkSetup(50, 0);
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(PW_EligibilityTestData.runner()) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_EligibilityResultDto> results = service().checkRoleClearance(setup.people, setup.roles);
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(10000, results.size(), 'One result per person and role');
            Assert.isTrue(queries <= 8, 'Within 8 queries, used ' + queries);
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU, used ' + cpu);
        }
    }

    @IsTest
    static void theSignedInPersonChecks50Shifts() {
        PW_EligibilityTestData.BulkSetup setup = new PW_EligibilityTestData.BulkSetup(5, 10);
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();
        PW_Identity identity = new PW_Identity(setup.people[0], PW_Identity.MODE_MAGIC_LINK, null);

        System.runAs(PW_EligibilityTestData.runner()) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_EligibilityResultDto> results = service().checkMyEligibility(identity, setup.shifts);
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(50, results.size(), 'One result per shift');
            Assert.isTrue(queries <= 10, 'Within 10 queries, used ' + queries);
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU, used ' + cpu);
            Set<Id> about = new Set<Id>();
            for (PW_EligibilityResultDto result : results) {
                about.add(result.contactId);
            }
            Assert.areEqual(new Set<Id>{ setup.people[0] }, about, 'Every result is about the signed-in person');
        }
    }
}
