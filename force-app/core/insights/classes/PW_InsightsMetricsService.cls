/**
 * The Metrics part of the Insights service: the Insights page tiles and trends, their CSV, the Ask
 * a question list and answers, and the lead team summary. Staff reads come from Metric Snapshots
 * in user mode (PW_InsightsMetricsSelector); the lead summary reads through
 * PW_InsightsMetricsSystem, limited to the shifts the signed-in lead leads.
 *
 * Small groups are hidden: a people count (Active, New, or Lapsed People) between 1 and the
 * Small Group Size, or any number for a period whose Active People is in that band, has no value.
 */
public with sharing class PW_InsightsMetricsService implements PW_IInsightsMetricsService {
    @TestVisible
    private static final String ACTIVE_PEOPLE = 'Active People';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_SMALL_GROUP = 10;
    private static final Integer MAX_YEARS = 5;
    private static final String DEFAULT_GRANULARITY = 'Month';
    private static final Set<String> GRANULARITIES = new Set<String>{ 'Day', 'Week', 'Month' };

    /** Metric picklist value to unit. The keys are every metric the page knows. */
    @TestVisible
    private static final Map<String, String> UNITS = new Map<String, String>{
        'Active People' => 'Count',
        'Hours' => 'Hours',
        'Shifts Filled' => 'Count',
        'Fill Rate' => 'Percent',
        'No-Show Rate' => 'Percent',
        'New People' => 'Count',
        'Lapsed People' => 'Count',
        'Retention Rate' => 'Percent'
    };
    /** Metrics that count people, hidden when the count itself is small. */
    private static final Set<String> PEOPLE_METRICS = new Set<String>{ 'Active People', 'New People', 'Lapsed People' };
    /** Metrics whose answer adds up over periods; the others answer with the latest period. */
    private static final Set<String> ADDITIVE_METRICS = new Set<String>{
        'Hours',
        'Shifts Filled',
        'New People',
        'Lapsed People'
    };
    /** Rates, averaged when several programs are chosen; other metrics add up across programs. */
    private static final Set<String> RATE_METRICS = new Set<String>{ 'Fill Rate', 'No-Show Rate', 'Retention Rate' };
    /** Message catalog key per metric, for the Console. */
    private static final Map<String, String> METRIC_LABEL_KEYS = new Map<String, String>{
        'Active People' => 'insights.metric.activePeople',
        'Hours' => 'insights.metric.hours',
        'Shifts Filled' => 'insights.metric.shiftsFilled',
        'Fill Rate' => 'insights.metric.fillRate',
        'No-Show Rate' => 'insights.metric.noShowRate',
        'New People' => 'insights.metric.newPeople',
        'Lapsed People' => 'insights.metric.lapsedPeople',
        'Retention Rate' => 'insights.metric.retentionRate'
    };
    /** The Ask a question list, in order: question key to its metric. */
    private static final Map<String, String> QUESTION_METRICS = new Map<String, String>{
        'how-many-active-people' => 'Active People',
        'how-many-hours' => 'Hours',
        'how-many-shifts-filled' => 'Shifts Filled',
        'how-full-are-shifts' => 'Fill Rate',
        'how-many-no-shows' => 'No-Show Rate',
        'how-many-new-volunteers' => 'New People',
        'how-many-lapsed' => 'Lapsed People',
        'how-many-come-back' => 'Retention Rate'
    };
    /** How many days back each question looks by default. */
    private static final Map<String, Integer> QUESTION_DAYS = new Map<String, Integer>{
        'how-many-active-people' => 90,
        'how-many-hours' => 365,
        'how-many-shifts-filled' => 90,
        'how-full-are-shifts' => 90,
        'how-many-no-shows' => 90,
        'how-many-new-volunteers' => 365,
        'how-many-lapsed' => 365,
        'how-many-come-back' => 365
    };

    /**
     * Tiles and trends for the Insights page, read from snapshots.
     * @param query the filters
     * @return one tile per metric and the trend points, oldest first
     */
    public PW_InsightsResultDto getInsights(PW_InsightsQueryDto query) {
        Set<String> metrics = new Checks().metrics(query);
        Series series = readSeries(query, metrics);
        PW_InsightsResultDto result = new PW_InsightsResultDto();
        result.tiles = new List<PW_MetricTileDto>();
        result.trend = new List<PW_TrendPointDto>();
        result.snapshotDate = series.latest;
        for (String metric : metrics) {
            result.trend.addAll(series.points(metric));
            result.tiles.add(tileFor(metric, series.points(metric)));
        }
        result.suppressedCount = series.hidden;
        return result;
    }

    /**
     * The numbers behind the Insights page as a CSV file: metric, period start, and value. Counts
     * and totals only, never names; hidden small-group values are left blank.
     * @param query the filters
     * @return a link to the saved file
     */
    public PW_FileLinkDto exportInsightsCsv(PW_InsightsQueryDto query) {
        Set<String> metrics = new Checks().metrics(query);
        Series series = readSeries(query, metrics);
        Map<String, String> metricLabels = new Map<String, String>();
        for (Schema.PicklistEntry entry : PW_Metric_Snapshot__c.PW_Metric__c.getDescribe().getPicklistValues()) {
            metricLabels.put(entry.getValue(), entry.getLabel());
        }
        List<String> lines = new List<String>{
            csvCell(PW_Metric_Snapshot__c.PW_Metric__c.getDescribe().getLabel()) +
            ',' +
            csvCell(PW_Metric_Snapshot__c.PW_Period_Start__c.getDescribe().getLabel()) +
            ',' +
            csvCell(PW_Metric_Snapshot__c.PW_Value__c.getDescribe().getLabel())
        };
        for (String metric : metrics) {
            for (PW_TrendPointDto point : series.points(metric)) {
                lines.add(
                    csvCell(metricLabels.get(metric)) +
                        ',' +
                        String.valueOf(point.periodStart) +
                        ',' +
                        csvNumber(point.value)
                );
            }
        }
        String fileName = 'portwood-insights-' + String.valueOf(Date.today()) + '.csv';
        ContentVersion file = new ContentVersion(
            Title = fileName,
            PathOnClient = fileName,
            VersionData = Blob.valueOf(String.join(lines, '\n') + '\n')
        );
        Database.insert(file, AccessLevel.USER_MODE);
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = file.Id;
        link.fileName = fileName;
        link.downloadUrl = '/sfc/servlet.shepherd/version/download/' + file.Id;
        return link;
    }

    /**
     * The Ask a question list.
     * @return one item per question
     */
    public List<PW_QuestionItemDto> listQuestions() {
        List<PW_QuestionItemDto> items = new List<PW_QuestionItemDto>();
        for (String questionKey : QUESTION_METRICS.keySet()) {
            PW_QuestionItemDto item = new PW_QuestionItemDto();
            item.questionKey = questionKey;
            item.labelKey = 'insights.question.' + questionKey.replace('-', '.');
            item.metricKeys = new List<String>{ QUESTION_METRICS.get(questionKey) };
            item.defaultDays = QUESTION_DAYS.get(questionKey);
            items.add(item);
        }
        return items;
    }

    /**
     * Answers one question for a range and programs: a number and its points. Counts and hours add
     * up over the periods; people now active and rates answer with the latest period.
     * @param questionKey a key from listQuestions
     * @param query the filters; its metric keys are ignored
     * @return the answer
     */
    public PW_AnswerResultDto answerQuestion(String questionKey, PW_InsightsQueryDto query) {
        String metric = QUESTION_METRICS.get(questionKey);
        if (metric == null) {
            throw PW_Exception.validation('PW_Error_Ins_Unknown_Question', 'Unknown question ' + questionKey);
        }
        new Checks().query(query);
        Series series = readSeries(query, new Set<String>{ metric });
        PW_AnswerResultDto answer = new PW_AnswerResultDto();
        answer.questionKey = questionKey;
        answer.unit = UNITS.get(metric);
        answer.points = series.points(metric);
        answer.suppressed = series.hidden > 0;
        Decimal total = 0;
        Decimal last;
        for (PW_TrendPointDto point : answer.points) {
            total += nz(point.value);
            last = point.value;
        }
        answer.value = ADDITIVE_METRICS.contains(metric) ? total : last;
        answer.value = answer.suppressed || answer.points.isEmpty() ? null : answer.value;
        return answer;
    }

    /**
     * The signed-in lead's shifts in a range: how many, how full, their hours, and no-shows.
     * @param identity the resolved portal identity; must hold the lead scope
     * @param range the dates
     * @return the summary for the shifts this lead leads, and no others
     */
    public PW_TeamSummaryDto getLedTeamSummary(PW_Identity identity, PW_DateRangeDto range) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_LEAD)) {
            throw PW_Exception.notAuthorized('Lead team summary needs a lead session');
        }
        new Checks().range(range, PW_Exception.LABEL_VALIDATION);
        return PW_InsightsMetricsSystem.ledTeamSummary(
            identity.contactId,
            Datetime.newInstance(range.startDate, Time.newInstance(0, 0, 0, 0)),
            Datetime.newInstance(range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0))
        );
    }

    private static Series readSeries(PW_InsightsQueryDto query, Set<String> metrics) {
        PW_InsightsMetricsSelector.SnapshotFilter filter = new PW_InsightsMetricsSelector.SnapshotFilter();
        filter.periodType = query.granularity == null ? DEFAULT_GRANULARITY : query.granularity;
        filter.fromDate = PW_InsightsMetricsSelector.periodStart(filter.periodType, query.range.startDate);
        filter.toDate = query.range.endDate;
        filter.metrics.addAll(metrics);
        filter.metrics.add(ACTIVE_PEOPLE);
        filter.programIds.addAll(query.programIds == null ? new List<Id>() : query.programIds);
        filter.programIds.remove(null);
        filter.chapterId = query.chapterId;
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Decimal smallGroup = settings?.PW_Small_Group_Threshold__c;
        return new Series(
            new PW_InsightsMetricsSelector().selectTotals(filter),
            smallGroup == null ? DEFAULT_SMALL_GROUP : smallGroup
        );
    }

    private static PW_MetricTileDto tileFor(String metric, List<PW_TrendPointDto> points) {
        PW_MetricTileDto tile = new PW_MetricTileDto();
        tile.metricKey = metric;
        tile.labelKey = METRIC_LABEL_KEYS.get(metric);
        tile.unit = UNITS.get(metric);
        tile.suppressed = false;
        Integer size = points.size();
        if (size > 0) {
            tile.value = points[size - 1].value;
            tile.suppressed = points[size - 1].suppressed;
        }
        if (size > 1) {
            tile.previousValue = points[size - 2].value;
        }
        return tile;
    }

    private static Decimal nz(Decimal value) {
        return value == null ? 0 : value;
    }

    private static String csvCell(String text) {
        return '"' + text.replace('"', '""') + '"';
    }

    private static String csvNumber(Decimal value) {
        return value == null ? '' : String.valueOf(value.setScale(2));
    }

    /**
     * Trend points per metric from the snapshot totals, with small groups hidden.
     */
    private class Series {
        private final Map<String, List<PW_TrendPointDto>> byMetric = new Map<String, List<PW_TrendPointDto>>();
        private final Map<Date, Decimal> activeByPeriod = new Map<Date, Decimal>();
        private final Decimal smallGroup;
        private Date latest;
        private Integer hidden = 0;

        private Series(List<AggregateResult> rows, Decimal smallGroup) {
            this.smallGroup = smallGroup;
            for (AggregateResult row : rows) {
                PW_TrendPointDto point = pointFrom(row);
                String metric = point.metricKey;
                if (!byMetric.containsKey(metric)) {
                    byMetric.put(metric, new List<PW_TrendPointDto>());
                }
                byMetric.get(metric).add(point);
                activeByPeriod.put(
                    point.periodStart,
                    metric == ACTIVE_PEOPLE ? point.value : activeByPeriod.get(point.periodStart)
                );
                latest = point.periodStart;
            }
            for (List<PW_TrendPointDto> points : byMetric.values()) {
                hide(points);
            }
        }

        private PW_TrendPointDto pointFrom(AggregateResult row) {
            PW_TrendPointDto point = new PW_TrendPointDto();
            point.metricKey = (String) row.get('metric');
            point.periodStart = (Date) row.get('periodStart');
            point.value = nz((Decimal) row.get('total'));
            if (RATE_METRICS.contains(point.metricKey)) {
                point.value = (point.value / (Integer) row.get('rowCount')).setScale(2);
            }
            return point;
        }

        private void hide(List<PW_TrendPointDto> points) {
            for (PW_TrendPointDto point : points) {
                Decimal people = PEOPLE_METRICS.contains(point.metricKey)
                    ? point.value
                    : activeByPeriod.get(point.periodStart);
                point.suppressed = isSmall(people) || isSmall(activeByPeriod.get(point.periodStart));
                hidden += point.suppressed ? 1 : 0;
                point.value = point.suppressed ? null : point.value;
            }
        }

        private Boolean isSmall(Decimal people) {
            return people != null && people > 0 && people < smallGroup;
        }

        private List<PW_TrendPointDto> points(String metric) {
            return byMetric.containsKey(metric) ? byMetric.get(metric) : new List<PW_TrendPointDto>();
        }
    }

    /**
     * Checks a request before anything is read.
     */
    private class Checks {
        private Set<String> metrics(PW_InsightsQueryDto query) {
            query(query);
            List<String> keys = query.metricKeys == null ? new List<String>() : query.metricKeys;
            if (keys.isEmpty()) {
                return new Set<String>(UNITS.keySet());
            }
            for (String metric : keys) {
                if (!UNITS.containsKey(metric)) {
                    throw PW_Exception.validation('PW_Error_Ins_Unknown_Metric', 'Unknown metric ' + metric);
                }
            }
            return new Set<String>(keys);
        }

        private void query(PW_InsightsQueryDto query) {
            if (query == null) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'An insights query is required');
            }
            range(query.range, 'PW_Error_Ins_Range_Too_Long');
            if (query.granularity != null && !GRANULARITIES.contains(query.granularity)) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'Unknown granularity ' + query.granularity
                );
            }
        }

        private void range(PW_DateRangeDto range, String tooLongKey) {
            if (range == null || range.startDate == null || range.endDate == null || range.startDate > range.endDate) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'A range needs a start on or before its end'
                );
            }
            if (range.startDate.addYears(MAX_YEARS) < range.endDate) {
                throw PW_Exception.validation(tooLongKey, 'The range is longer than five years');
            }
        }
    }
}
