/**
 * The Snapshots part of the Insights service: writes the night's Metric Snapshots and starts
 * rebuilds of past days.
 *
 * For one day it writes a Day row, a week-to-date row (weeks start on Monday), and a month-to-date
 * row for every metric, per program (with its chapter), per chapter, and for the whole
 * organization (no program, no chapter). Contact-based metrics (Lapsed People, Retention Rate) have
 * chapter and organization rows only. Each row's Snapshot Key joins its period, start date,
 * metric, program, and chapter, so taking a day again updates its rows instead of adding copies.
 *
 * Definitions: Active People are distinct people with a Completed assignment or an approved time
 * entry; Hours add Completed assignment hours (unless rejected) and approved time entry hours;
 * Shifts Filled counts places taken (Confirmed, Checked In, Completed, No Show); Fill Rate is
 * places taken over places offered; No-Show Rate is no-shows over Completed plus no-shows; New
 * People are Completed first shifts; Lapsed People are people whose last shift was Days Until
 * Lapsed ago; Retention Rate is the share of people who first served over a year ago and served
 * within Days Until Lapsed. Rates are percents.
 */
public with sharing class PW_InsightsSnapshotsService implements PW_IInsightsSnapshotsService {
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_LAPSE_DAYS = 120;
    private static final Integer MAX_YEARS = 5;
    // A Monday, so weeks start on Monday whatever the user's locale.
    private static final Date FIRST_MONDAY = Date.newInstance(1900, 1, 1);

    // The running totals of one takeSnapshots call, per bucket key (period, program, chapter).
    private Date day;
    private Map<String, Date> starts;
    private Map<String, PW_Metric_Snapshot__c> templates;
    private Map<String, Map<String, Decimal>> sums;
    private Map<String, Set<Id>> people;

    /**
     * Writes the Metric Snapshots for one day.
     * @param snapshotDate the day; null means yesterday
     * @return what was written
     */
    public PW_SnapshotResultDto takeSnapshots(Date snapshotDate) {
        checkMayWrite();
        startDay(snapshotDate == null ? Date.today().addDays(-1) : snapshotDate);
        PW_InsightsSnapshotsSelector selector = new PW_InsightsSnapshotsSelector();
        // The week may start up to six days before the month; facts outside a period are skipped.
        Date fromDate = starts.get('Month').addDays(-6);
        for (PW_InsightsSnapshotsSelector.Fact fact : selector.selectFacts(fromDate, day, lapseDays())) {
            add(fact);
        }
        List<PW_Metric_Snapshot__c> rows = snapshots(
            selector.selectSaved(starts.keySet(), new Set<Date>(starts.values()))
        );
        PW_MetricSnapshotJob.saveSnapshots(rows);
        Set<String> metrics = new Set<String>();
        for (PW_Metric_Snapshot__c row : rows) {
            metrics.add(row.PW_Metric__c);
        }
        PW_SnapshotResultDto result = new PW_SnapshotResultDto();
        result.snapshotDate = day;
        result.rowsWritten = rows.size();
        result.metrics = metrics.size();
        return result;
    }

    /**
     * Starts PW_MetricSnapshotJob to take the snapshots of every day in a past range again. Only a
     * user who may create and edit Metric Snapshots (Portwood Admin) may do this.
     * @param range the days
     * @return the number of days queued
     */
    public Integer rebuildSnapshots(PW_DateRangeDto range) {
        checkRange(range);
        checkMayWrite();
        Database.executeBatch(
            new PW_MetricSnapshotJob(range.startDate, range.endDate),
            PW_MetricSnapshotJob.DAYS_PER_BATCH
        );
        return range.startDate.daysBetween(range.endDate) + 1;
    }

    /**
     * The Snapshot Key of a row: period, start date, metric, program, and chapter joined
     * ("null" for none).
     * @param row a snapshot with those fields set
     * @return the key
     */
    @TestVisible
    private static String snapshotKey(PW_Metric_Snapshot__c row) {
        return String.join(
            new List<String>{
                row.PW_Period_Type__c,
                String.valueOf(row.PW_Period_Start__c),
                row.PW_Metric__c,
                String.valueOf(row.PW_Program__c),
                String.valueOf(row.PW_Chapter__c)
            },
            '|'
        );
    }

    private static void checkMayWrite() {
        Schema.DescribeSObjectResult snapshots = Schema.SObjectType.PW_Metric_Snapshot__c;
        Boolean mayEdit = snapshots.isCreateable() && snapshots.isUpdateable();
        if (!mayEdit) {
            throw PW_Exception.notAuthorized('Only a user who may edit Metric Snapshots may write them');
        }
    }

    private static void checkRange(PW_DateRangeDto range) {
        Boolean ordered =
            range != null &&
            range.startDate != null &&
            range.endDate != null &&
            range.startDate <= range.endDate;
        if (!ordered) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A range needs a start on or before its end');
        }
        if (range.startDate.addYears(MAX_YEARS) < range.endDate) {
            throw PW_Exception.validation('PW_Error_Ins_Range_Too_Long', 'The range is longer than five years');
        }
    }

    private static Integer lapseDays() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Decimal days = settings?.PW_Lapse_Days__c;
        return days == null ? DEFAULT_LAPSE_DAYS : days.intValue();
    }

    private void startDay(Date snapshotDay) {
        day = snapshotDay;
        starts = new Map<String, Date>{
            'Day' => day,
            'Week' => day.addDays(-Math.mod(FIRST_MONDAY.daysBetween(day), 7)),
            'Month' => day.toStartOfMonth()
        };
        templates = new Map<String, PW_Metric_Snapshot__c>();
        sums = new Map<String, Map<String, Decimal>>();
        people = new Map<String, Set<Id>>();
    }

    private void add(PW_InsightsSnapshotsSelector.Fact fact) {
        for (String period : starts.keySet()) {
            if (fact.day >= starts.get(period) && fact.day <= day) {
                // A fact with no program (or no chapter) names the same bucket twice; a set counts it once.
                Set<String> keys = new Set<String>{
                    bucketKey(period, fact.programId, fact.chapterId),
                    bucketKey(period, null, fact.chapterId),
                    bucketKey(period, null, null)
                };
                for (String key : keys) {
                    addTo(key, fact);
                }
            }
        }
    }

    private String bucketKey(String period, Id programId, Id chapterId) {
        String key = period + '|' + programId + '|' + chapterId;
        if (!templates.containsKey(key)) {
            templates.put(
                key,
                new PW_Metric_Snapshot__c(
                    PW_Period_Type__c = period,
                    PW_Period_Start__c = starts.get(period),
                    PW_Program__c = programId,
                    PW_Chapter__c = chapterId
                )
            );
            sums.put(key, new Map<String, Decimal>());
            people.put(key, new Set<Id>());
        }
        return key;
    }

    private void addTo(String key, PW_InsightsSnapshotsSelector.Fact fact) {
        sums.get(key).put(fact.measure, sum(key, fact.measure) + fact.amount);
        if (fact.measure == PW_InsightsSnapshotsSelector.PERSON) {
            people.get(key).add(fact.contactId);
        }
    }

    private Decimal sum(String key, String measure) {
        Decimal value = sums.get(key).get(measure);
        return value == null ? 0 : value;
    }

    private Map<String, Decimal> valuesFor(String key) {
        Map<String, Decimal> values = new Map<String, Decimal>{
            'Active People' => countPeople(key),
            'Hours' => sum(key, PW_InsightsSnapshotsSelector.HOURS),
            'Shifts Filled' => sum(key, PW_InsightsSnapshotsSelector.FILLED),
            'Fill Rate' => percent(
                sum(key, PW_InsightsSnapshotsSelector.FILLED),
                sum(key, PW_InsightsSnapshotsSelector.PLACES)
            ),
            'No-Show Rate' => percent(
                sum(key, PW_InsightsSnapshotsSelector.NO_SHOWS),
                sum(key, PW_InsightsSnapshotsSelector.EXPECTED)
            ),
            'New People' => sum(key, PW_InsightsSnapshotsSelector.FIRST_SHIFTS)
        };
        if (templates.get(key).PW_Program__c == null) {
            values.put('Lapsed People', sum(key, PW_InsightsSnapshotsSelector.LAPSED));
            values.put(
                'Retention Rate',
                percent(
                    sum(key, PW_InsightsSnapshotsSelector.RETAINED),
                    sum(key, PW_InsightsSnapshotsSelector.VETERANS)
                )
            );
        }
        return values;
    }

    private Integer countPeople(String key) {
        Set<Id> members = people.get(key).clone();
        members.remove(null);
        return members.size();
    }

    private static Decimal percent(Decimal part, Decimal whole) {
        return whole == 0 ? null : (100 * part / whole).setScale(2);
    }

    private static void addIfValued(List<PW_Metric_Snapshot__c> rows, PW_Metric_Snapshot__c row) {
        if (row.PW_Value__c != null) {
            rows.add(row);
        }
    }

    private List<PW_Metric_Snapshot__c> snapshots(List<PW_Metric_Snapshot__c> saved) {
        Map<String, Id> savedIds = new Map<String, Id>();
        for (PW_Metric_Snapshot__c row : saved) {
            savedIds.put(snapshotKey(row), row.Id);
        }
        List<PW_Metric_Snapshot__c> rows = new List<PW_Metric_Snapshot__c>();
        for (String key : templates.keySet()) {
            Map<String, Decimal> values = valuesFor(key);
            for (String metric : values.keySet()) {
                PW_Metric_Snapshot__c row = templates.get(key).clone();
                row.PW_Metric__c = metric;
                row.PW_Value__c = values.get(metric);
                row.PW_Unique_Ref__c = snapshotKey(row);
                row.Id = savedIds.get(row.PW_Unique_Ref__c);
                addIfValued(rows, row);
            }
        }
        return rows;
    }
}
