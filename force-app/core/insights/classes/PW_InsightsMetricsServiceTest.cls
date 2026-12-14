/**
 * Tests for PW_InsightsMetricsService: Insights page tiles and trends from snapshots, small-group
 * hiding, the CSV, Ask a question, and the lead team summary.
 */
@IsTest(testFor='ApexClass:PW_InsightsMetricsService')
private class PW_InsightsMetricsServiceTest {
    private static final Date THIS_MONTH = Date.today().toStartOfMonth();
    private static final Date LAST_MONTH = THIS_MONTH.addMonths(-1);
    private static Id snapshotProgramId;

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static Id program() {
        snapshotProgramId = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne().Id;
        return snapshotProgramId;
    }

    private static Map<Schema.SObjectField, Object> snapshot(String metric, Date start, Decimal value) {
        return new Map<Schema.SObjectField, Object>{
            PW_Metric_Snapshot__c.PW_Program__c => snapshotProgramId,
            PW_Metric_Snapshot__c.PW_Metric__c => metric,
            PW_Metric_Snapshot__c.PW_Period_Type__c => 'Month',
            PW_Metric_Snapshot__c.PW_Period_Start__c => start,
            PW_Metric_Snapshot__c.PW_Value__c => value
        };
    }

    private static PW_InsightsQueryDto query(Date startDate, Id programId, List<String> metrics) {
        PW_InsightsQueryDto query = new PW_InsightsQueryDto();
        query.range = new PW_DateRangeDto();
        query.range.startDate = startDate;
        query.range.endDate = Date.today();
        query.programIds = programId == null ? new List<Id>() : new List<Id>{ programId };
        query.metricKeys = metrics;
        query.granularity = 'Month';
        return query;
    }

    private static String refusalKey(PW_InsightsQueryDto query) {
        try {
            new PW_InsightsMetricsService().getInsights(query);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void tilesAndTrendsComeFromSnapshots() {
        User casey = coordinator();
        Id foodBank = program();
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    snapshot('Active People', LAST_MONTH, 40),
                    snapshot('Active People', THIS_MONTH, 52)
                }
            );
        System.runAs(casey) {
            PW_InsightsResultDto result = new PW_InsightsMetricsService()
                .getInsights(query(LAST_MONTH, foodBank, new List<String>{ 'Active People' }));
            Assert.areEqual(1, result.tiles.size(), 'One tile per metric');
            PW_MetricTileDto tile = result.tiles[0];
            Assert.areEqual('Active People', tile.metricKey, 'The metric asked for');
            Assert.isTrue(tile.value == 52, 'The latest period');
            Assert.isTrue(tile.previousValue == 40, 'The period before');
            Assert.areEqual('Count', tile.unit, 'People are counted');
            Assert.isFalse(tile.suppressed, 'Fifty-two people is not a small group');
            Assert.isNotNull(tile.labelKey, 'Every tile has a label key');
            Assert.areEqual(2, result.trend.size(), 'Two months of points');
            Assert.isTrue(result.trend[0].value == 40, 'Oldest first');
            Assert.isTrue(result.trend[1].value == 52, 'Newest last');
            Assert.areEqual(THIS_MONTH, result.snapshotDate, 'The latest snapshot used');
            Assert.areEqual(0, result.suppressedCount, 'Nothing hidden');
        }
    }

    @IsTest
    static void smallGroupsAreHidden() {
        User casey = coordinator();
        Id foodBank = program();
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    snapshot('Active People', THIS_MONTH, 4),
                    snapshot('Hours', THIS_MONTH, 30)
                }
            );
        System.runAs(casey) {
            PW_InsightsResultDto result = new PW_InsightsMetricsService()
                .getInsights(query(THIS_MONTH, foodBank, new List<String>{ 'Active People', 'Hours' }));
            for (PW_MetricTileDto tile : result.tiles) {
                Assert.isTrue(tile.suppressed, tile.metricKey + ' is drawn from four people and is hidden');
                Assert.isNull(tile.value, tile.metricKey + ' shows no value');
            }
            Assert.isTrue(result.suppressedCount >= 1, 'Hidden numbers are counted');
        }
    }

    @IsTest
    static void refusesBadQueries() {
        User casey = coordinator();
        System.runAs(casey) {
            Assert.areEqual(
                'PW_Error_Ins_Unknown_Metric',
                refusalKey(query(THIS_MONTH, null, new List<String>{ 'Volunteer Shoe Size' })),
                'An unknown metric is refused'
            );
            Assert.areEqual(
                'PW_Error_Ins_Range_Too_Long',
                refusalKey(query(Date.today().addYears(-6), null, new List<String>{ 'Hours' })),
                'Six years is too long'
            );
            PW_InsightsQueryDto backwards = query(Date.today().addDays(30), null, new List<String>{ 'Hours' });
            Assert.areEqual('PW_Error_Validation', refusalKey(backwards), 'A range that ends before it starts');
            PW_InsightsQueryDto weekly = query(THIS_MONTH, null, null);
            weekly.granularity = 'Fortnight';
            Assert.areEqual('PW_Error_Validation', refusalKey(weekly), 'An unknown granularity');
            Assert.areEqual('PW_Error_Validation', refusalKey(null), 'No query at all');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessSeesNothing() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Id foodBank = program();
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(new List<Map<Schema.SObjectField, Object>>{ snapshot('Hours', THIS_MONTH, 300) });
        System.runAs(una) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusalKey(query(THIS_MONTH, foodBank, new List<String>{ 'Hours' })),
                'No read access to Metric Snapshots means no numbers'
            );
        }
    }

    @IsTest
    static void twoHundredSnapshotsStayWithinBudget() {
        User casey = coordinator();
        Id foodBank = program();
        List<String> metrics = new List<String>(PW_InsightsMetricsService.UNITS.keySet());
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < 200; index++) {
            rows.add(snapshot(metrics[Math.mod(index, 8)], THIS_MONTH.addMonths(-Math.mod(index, 25)), 20 + index));
        }
        PW_TestDataFactoryOperations.metricSnapshot().insertRows(rows);
        System.runAs(casey) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_InsightsResultDto result = new PW_InsightsMetricsService()
                .getInsights(query(Date.today().addMonths(-24), null, new List<String>()));
            Integer used = Limits.getQueries() - queriesBefore;
            Test.stopTest();
            Assert.isTrue(used <= 8, 'At most 8 queries, used ' + used);
            Assert.areEqual(8, result.tiles.size(), 'No metrics asked for means all eight');
            Assert.areEqual(0, result.trend.size(), 'Only program rows exist, so the whole-organization view is empty');
            result = new PW_InsightsMetricsService()
                .getInsights(query(Date.today().addMonths(-24), foodBank, new List<String>()));
            Assert.isTrue(result.trend.size() > 100, 'The program view has the 25 months of points');
        }
    }

    @IsTest
    static void exportsCountsAndTotalsWithoutNames() {
        User casey = coordinator();
        Id foodBank = program();
        Contact ava = PW_TestDataFactory.contact().put('FirstName', 'Ava').put('LastName', 'Reed').insertOne();
        PW_TestDataFactoryScheduling.assignment().withContact(ava.Id).withStatus('Completed').insertOne();
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    snapshot('Active People', THIS_MONTH, 52),
                    snapshot('Hours', THIS_MONTH, 310)
                }
            );
        System.runAs(casey) {
            PW_FileLinkDto link = new PW_InsightsMetricsService()
                .exportInsightsCsv(query(THIS_MONTH, foodBank, new List<String>{ 'Active People', 'Hours' }));
            Assert.isTrue(link.fileName.endsWith('.csv'), 'A CSV file');
            Assert.isTrue(link.downloadUrl.contains(link.contentVersionId), 'The link opens the saved file');
            String csv = [SELECT VersionData FROM ContentVersion WHERE Id = :link.contentVersionId WITH USER_MODE]
                .VersionData.toString();
            List<String> lines = csv.trim().split('\n');
            Assert.areEqual(3, lines.size(), 'A header row and one row per metric: ' + csv);
            Assert.isTrue(lines[1].startsWith('"Active People",') && lines[1].endsWith(',52.00'), lines[1]);
            Assert.isTrue(lines[2].startsWith('"Hours",') && lines[2].endsWith(',310.00'), lines[2]);
            Assert.isFalse(csv.contains('Ava') || csv.contains('Reed') || csv.contains(ava.Id), 'No names or Ids');
        }
    }

    @IsTest
    static void exportRefusesAnUnknownMetricAndSavesNothing() {
        User casey = coordinator();
        System.runAs(casey) {
            try {
                new PW_InsightsMetricsService()
                    .exportInsightsCsv(query(THIS_MONTH, null, new List<String>{ 'Volunteer Shoe Size' }));
                Assert.fail('An unknown metric is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Ins_Unknown_Metric', error.getLabelKey(), 'The unknown-metric message');
            }
            Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH USER_MODE], 'No file saved');
        }
    }

    @IsTest
    static void listsQuestionsWithKnownMetrics() {
        User casey = coordinator();
        System.runAs(casey) {
            List<PW_QuestionItemDto> questions = new PW_InsightsMetricsService().listQuestions();
            Set<String> keys = new Set<String>();
            for (PW_QuestionItemDto question : questions) {
                Assert.isTrue(keys.add(question.questionKey), 'Unique key ' + question.questionKey);
                Assert.isNotNull(question.labelKey, 'A label key');
                Assert.isTrue(
                    PW_InsightsMetricsService.UNITS.keySet().containsAll(question.metricKeys),
                    'Known metrics'
                );
                Assert.isFalse(question.metricKeys.isEmpty(), 'At least one metric');
                Assert.isTrue(question.defaultDays > 0, 'A default range');
            }
            Assert.areEqual(8, questions.size(), 'Eight ready-made questions');
        }
    }

    @IsTest
    static void answersAQuestionWithATotalAndPoints() {
        User casey = coordinator();
        Id foodBank = program();
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    snapshot('New People', THIS_MONTH.addMonths(-2), 12),
                    snapshot('New People', LAST_MONTH, 15),
                    snapshot('New People', THIS_MONTH, 20),
                    snapshot('Fill Rate', LAST_MONTH, 80),
                    snapshot('Fill Rate', THIS_MONTH, 90)
                }
            );
        System.runAs(casey) {
            PW_InsightsMetricsService service = new PW_InsightsMetricsService();
            PW_AnswerResultDto answer = service.answerQuestion(
                'how-many-new-volunteers',
                query(THIS_MONTH.addMonths(-2), foodBank, new List<String>())
            );
            Assert.isTrue(answer.value == 47, 'New people add up over the months');
            Assert.areEqual('Count', answer.unit, 'People are counted');
            Assert.isFalse(answer.suppressed, 'Not a small group');
            Assert.areEqual(3, answer.points.size(), 'One point per month');
            Assert.isTrue(answer.points[0].value == 12, 'Oldest first');
            PW_AnswerResultDto fullness = service.answerQuestion(
                'how-full-are-shifts',
                query(THIS_MONTH.addMonths(-2), foodBank, null)
            );
            Assert.isTrue(fullness.value == 90, 'A rate is the latest period, not a sum');
            Assert.areEqual('Percent', fullness.unit, 'A rate is a percent');
            try {
                service.answerQuestion('what-is-the-weather', query(THIS_MONTH, foodBank, null));
                Assert.fail('An unknown question is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Ins_Unknown_Question', error.getLabelKey(), 'The unknown-question message');
            }
        }
    }

    @IsTest
    static void leadSummaryCountsOnlyTheLeadsShifts() {
        User guestLike = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Contact leo = PW_TestDataFactory.contact().put('PW_Is_Lead__c', true).insertOne();
        Contact rita = PW_TestDataFactory.contact().insertOne();
        Datetime noon = Datetime.newInstance(Date.today(), Time.newInstance(12, 0, 0, 0));
        List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => leo.Id,
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_End__c => noon.addHours(3)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => leo.Id,
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_End__c => noon.addHours(3)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => rita.Id,
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_End__c => noon.addHours(3)
                    }
                }
            );
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < 8; index++) {
            rows.add(assignmentRow(shifts[Math.mod(index, 2)].Id, 'Completed', 3));
        }
        rows.add(assignmentRow(shifts[0].Id, 'No Show', null));
        for (Integer index = 0; index < 5; index++) {
            rows.add(assignmentRow(shifts[2].Id, 'Completed', 4));
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        PW_DateRangeDto month = new PW_DateRangeDto();
        month.startDate = THIS_MONTH;
        month.endDate = THIS_MONTH.addMonths(1).addDays(-1);
        System.runAs(guestLike) {
            PW_TeamSummaryDto summary = new PW_InsightsMetricsService()
                .getLedTeamSummary(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), month);
            Assert.areEqual(2, summary.shiftsLed, 'Only Leo\'s two shifts');
            Assert.isTrue(summary.fillRate == 0.9, 'Nine of ten places filled: ' + summary.fillRate);
            Assert.isTrue(summary.hoursThisMonth == 24, 'Eight people times three hours: ' + summary.hoursThisMonth);
            Assert.areEqual(1, summary.noShowsThisMonth, 'One no-show');
        }
    }

    private static Map<Schema.SObjectField, Object> assignmentRow(Id shiftId, String status, Decimal hours) {
        return new Map<Schema.SObjectField, Object>{
            PW_Assignment__c.PW_Shift__c => shiftId,
            PW_Assignment__c.PW_Status__c => status,
            PW_Assignment__c.PW_Hours__c => hours
        };
    }

    @IsTest
    static void leadSummaryRefusesWithoutALeadSessionOrWithABadRange() {
        Contact leo = PW_TestDataFactory.contact().insertOne();
        PW_DateRangeDto backwards = new PW_DateRangeDto();
        backwards.startDate = Date.today();
        backwards.endDate = Date.today().addDays(-1);
        Id leoId = leo.Id;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_InsightsMetricsService service = new PW_InsightsMetricsService();
            List<Object[]> cases = new List<Object[]>{
                new List<Object>{ null, PW_Exception.LABEL_NOT_AUTHORIZED },
                new List<Object>{
                    new PW_Identity(leoId, PW_Identity.MODE_MAGIC_LINK, null),
                    PW_Exception.LABEL_NOT_AUTHORIZED
                },
                new List<Object>{ new PW_Identity(leoId, PW_Identity.MODE_LEAD, null), PW_Exception.LABEL_VALIDATION }
            };
            for (Object[] item : cases) {
                try {
                    service.getLedTeamSummary((PW_Identity) item[0], backwards);
                    Assert.fail('Refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(item[1], error.getLabelKey(), 'The right refusal');
                }
            }
        }
    }
}
