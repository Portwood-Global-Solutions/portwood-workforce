/**
 * Tests for PW_InsightsMetricsSelector: which Metric Snapshot rows each filter adds up.
 */
@IsTest(testFor='ApexClass:PW_InsightsMetricsSelector')
private class PW_InsightsMetricsSelectorTest {
    private static final Date THIS_MONTH = Date.today().toStartOfMonth();

    private static Map<Schema.SObjectField, Object> row(Id programId, Id chapterId, String metric) {
        return new Map<Schema.SObjectField, Object>{
            PW_Metric_Snapshot__c.PW_Program__c => programId,
            PW_Metric_Snapshot__c.PW_Chapter__c => chapterId,
            PW_Metric_Snapshot__c.PW_Metric__c => metric,
            PW_Metric_Snapshot__c.PW_Period_Type__c => 'Month',
            PW_Metric_Snapshot__c.PW_Period_Start__c => THIS_MONTH,
            PW_Metric_Snapshot__c.PW_Value__c => 1
        };
    }

    private static PW_InsightsMetricsSelector.SnapshotFilter filter(Set<Id> programIds, Id chapterId) {
        PW_InsightsMetricsSelector.SnapshotFilter filter = new PW_InsightsMetricsSelector.SnapshotFilter();
        filter.periodType = 'Month';
        filter.fromDate = THIS_MONTH;
        filter.toDate = Date.today();
        filter.metrics = new Set<String>{ 'Hours' };
        filter.programIds = programIds;
        filter.chapterId = chapterId;
        return filter;
    }

    @IsTest
    static void readsProgramChapterAndWholeOrganizationRows() {
        Id north = PW_TestDataFactoryPrograms.chapter().insertOne().Id;
        Id foodBank = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north).insertOne().Id;
        Id pantry = PW_TestDataFactoryPrograms.program().insertOne().Id;
        List<PW_Metric_Snapshot__c> saved = PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    row(foodBank, north, 'Hours'),
                    row(pantry, null, 'Hours'),
                    row(null, north, 'Hours'),
                    row(null, null, 'Hours'),
                    row(null, null, 'Fill Rate')
                }
            );
        PW_InsightsMetricsSelector selector = new PW_InsightsMetricsSelector();
        List<AggregateResult> programRows;
        List<AggregateResult> programInChapter;
        List<AggregateResult> chapterRows;
        List<AggregateResult> orgRows;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            programRows = selector.selectTotals(filter(new Set<Id>{ foodBank, pantry }, null));
            programInChapter = selector.selectTotals(filter(new Set<Id>{ foodBank, pantry }, north));
            chapterRows = selector.selectTotals(filter(new Set<Id>(), north));
            orgRows = selector.selectTotals(filter(new Set<Id>(), null));
        }
        Assert.areEqual(2, programRows[0].get('rowCount'), 'Both programs add up');
        Assert.areEqual(1, programInChapter[0].get('rowCount'), 'Only the program in the chapter');
        Assert.areEqual(1, chapterRows[0].get('rowCount'), 'Only the chapter row');
        Assert.areEqual(1, orgRows.size(), 'Only the whole-organization Hours row');
        Assert.areEqual(1, orgRows[0].get('rowCount'), 'One whole-organization row');
        Assert.areEqual(5, saved.size(), 'Five rows saved');
    }

    @IsTest
    static void periodsStartOnTheDayMondayOrFirst() {
        Date wednesday = Date.newInstance(2026, 12, 9);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual(
                Date.newInstance(2026, 12, 7),
                PW_InsightsMetricsSelector.periodStart('Week', wednesday),
                'Monday'
            );
            Assert.areEqual(
                Date.newInstance(2026, 12, 1),
                PW_InsightsMetricsSelector.periodStart('Month', wednesday),
                'The 1st'
            );
            Assert.areEqual(wednesday, PW_InsightsMetricsSelector.periodStart('Day', wednesday), 'The day itself');
        }
    }

    @IsTest
    static void refusesAUserWhoCannotReadSnapshots() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(una) {
            try {
                new PW_InsightsMetricsSelector().selectTotals(filter(new Set<Id>(), null));
                Assert.fail('Refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
    }
}
