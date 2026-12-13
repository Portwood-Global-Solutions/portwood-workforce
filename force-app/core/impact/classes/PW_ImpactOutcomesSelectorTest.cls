/**
 * Tests for PW_ImpactOutcomesSelector: the metric, total, program, shift, and event reads, in user
 * mode.
 */
@IsTest(testFor='ApexClass:PW_ImpactOutcomesSelector')
private class PW_ImpactOutcomesSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsMetricsWithTheirProgram() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Pantry').insertOne();
            PW_Impact_Metric__c metric = PW_TestDataFactoryOperations.impactMetric()
                .put('PW_Program__c', program.Id)
                .insertOne();
            PW_ImpactOutcomesSelector selector = new PW_ImpactOutcomesSelector();

            List<PW_Impact_Metric__c> byId = selector.selectWithProgram(new Set<Id>{ metric.Id });
            Assert.areEqual('Food Pantry', byId[0].PW_Program__r.Name, 'The program name should be read');
            Assert.areEqual(1, selector.selectAllWithProgram().size(), 'Every metric should be read');
            Assert.areEqual(1, selector.selectById(new Set<Id>{ metric.Id }).size(), 'The base read by Id should work');
            Assert.areEqual(1, selector.selectPrograms(new Set<Id>{ program.Id }).size(), 'The program should be read');
        }
    }

    @IsTest
    static void totalsEntriesByMonth() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c metric = PW_TestDataFactoryOperations.impactMetric().insertOne();
            PW_TestDataFactoryOperations.impactEntry().withImpactMetric(metric.Id).insertMany(200);
            List<AggregateResult> rows = new PW_ImpactOutcomesSelector().selectMonthlyTotals(new Set<Id>{ metric.Id });
            Assert.areEqual(1, rows.size(), 'Entries on one day fall in one month');
            Assert.areEqual(200, rows[0].get('entries'), 'Every entry should be counted');
            Assert.areEqual(20000, (Decimal) rows[0].get('amount'), 'Every amount should be summed');
        }
    }

    @IsTest
    static void readsTheProgramOfAShiftAndAnEvent() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Event__c event = PW_TestDataFactoryEvents.event().withProgram(program.Id).insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_ImpactOutcomesSelector selector = new PW_ImpactOutcomesSelector();

            Assert.isNotNull(
                selector.selectShiftPrograms(new Set<Id>{ shift.Id })[0].PW_Role__r.PW_Program__c,
                'The shift role program should be read'
            );
            Assert.areEqual(
                program.Id,
                selector.selectEventPrograms(new Set<Id>{ event.Id })[0].PW_Program__c,
                'The event program should be read'
            );
        }
    }

    @IsTest
    static void aUserWithNoAccessReadsNothing() {
        PW_TestDataFactoryOperations.impactMetric().insertOne();
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                List<PW_Impact_Metric__c> metrics = new PW_ImpactOutcomesSelector().selectAllWithProgram();
                Assert.isTrue(metrics.isEmpty(), 'A user with no access should see no metrics');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode should refuse the read');
            }
        }
    }
}
