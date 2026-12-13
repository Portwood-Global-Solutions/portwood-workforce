/**
 * The Outcomes part of the Impact service: the outcomes the org counts (Impact Metrics) and logging
 * them (Impact Entries). Staff operations run in user mode through PW_ImpactOutcomesSelector; the
 * shift lead operations run through PW_ImpactOutcomesSystem, limited to the shifts the lead leads.
 * Metrics are retired (active false), never deleted. Logging answers one RecordResult per entry,
 * using the entry rules in PW_ImpactOutcomesSystem.EntryPlan for both paths.
 */
public with sharing class PW_ImpactOutcomesService implements PW_IImpactOutcomesService {
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer NAME_MAX = 80;
    private static final Integer UNIT_MAX = 40;
    private static final Integer TEXT_MAX = 255;
    private static final Set<Integer> MONTHS = new Set<Integer>{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 };

    private final PW_ImpactOutcomesSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ImpactOutcomesService() {
        this.selector = new PW_ImpactOutcomesSelector();
    }

    /**
     * Saves an outcome the org counts. Retire one by saving it with active false.
     * @param draft the metric
     * @return the saved metric with its totals
     */
    public PW_ImpactMetricViewDto saveMetric(PW_ImpactMetricDraftDto draft) {
        validate(draft);
        checkProgram(draft.programId);
        PW_Impact_Metric__c record = toRecord(draft);
        upsertMetric(record);
        Set<Id> ids = new Set<Id>{ record.Id };
        List<AggregateResult> totals = draft.metricId == null
            ? new List<AggregateResult>()
            : selector.selectMonthlyTotals(ids);
        List<PW_ImpactMetricViewDto> views = toViews(selector.selectWithProgram(ids), totals);
        if (views.isEmpty()) {
            throw PW_Exception.notAuthorized('The saved metric is not visible');
        }
        return views[0];
    }

    /**
     * The org's outcomes, active and retired, with totals this year and entry counts.
     * @return one view per metric, in name order
     */
    public List<PW_ImpactMetricViewDto> listMetrics() {
        List<PW_Impact_Metric__c> metrics = selector.selectAllWithProgram();
        if (metrics.isEmpty()) {
            return new List<PW_ImpactMetricViewDto>();
        }
        return toViews(metrics, selector.selectMonthlyTotals(new Map<Id, PW_Impact_Metric__c>(metrics).keySet()));
    }

    /**
     * Staff log outcomes. A retired metric, a negative number, or a missing answer fails only its
     * own entry.
     * @param entries at most 200 entries
     * @return one result per entry, in order
     */
    public List<PW_RecordResultDto> logImpact(List<PW_ImpactEntryInputDto> entries) {
        PW_ImpactOutcomesSystem.EntryPlan plan = new PW_ImpactOutcomesSystem.EntryPlan(
            entries,
            PW_ImpactOutcomesSystem.Source.STAFF
        );
        plan.metrics = new Map<Id, PW_Impact_Metric__c>(selector.selectWithProgram(plan.metricIds));
        plan.shifts = new Map<Id, PW_Shift__c>(selector.selectShiftPrograms(plan.shiftIds));
        plan.events = new Map<Id, PW_Event__c>(selector.selectEventPrograms(plan.eventIds));
        List<PW_Impact_Entry__c> records = plan.build();
        return plan.results(
            records.isEmpty() ? new List<Database.SaveResult>() : Database.insert(records, false, AccessLevel.USER_MODE)
        );
    }

    /**
     * A shift lead logs outcomes for shifts they lead.
     * @param identity the resolved portal identity
     * @param entries at most 20 entries
     * @return one result per entry, in order
     */
    public List<PW_RecordResultDto> logLedImpact(PW_Identity identity, List<PW_ImpactEntryInputDto> entries) {
        return new PW_ImpactOutcomesSystem().logLedImpact(identity, entries);
    }

    /**
     * The active outcomes a shift lead may log.
     * @param identity the resolved portal identity
     * @return the active metrics in name order
     */
    public List<PW_ImpactMetricViewDto> listActiveMetricsForLead(PW_Identity identity) {
        return new PW_ImpactOutcomesSystem().listActiveMetrics(identity);
    }

    /**
     * Builds metric views from metrics and their monthly totals.
     * @param metrics the metrics, with Program name when wanted
     * @param rows rows from PW_ImpactOutcomesSelector.selectMonthlyTotals, or none
     * @return one view per metric, in the metrics' order
     */
    public static List<PW_ImpactMetricViewDto> toViews(List<PW_Impact_Metric__c> metrics, List<AggregateResult> rows) {
        Totals totals = new Totals(thisYearStart(), rows);
        List<PW_ImpactMetricViewDto> views = new List<PW_ImpactMetricViewDto>();
        for (PW_Impact_Metric__c metric : metrics) {
            PW_ImpactMetricViewDto view = new PW_ImpactMetricViewDto();
            view.metricId = metric.Id;
            view.name = metric.Name;
            view.unit = metric.PW_Unit__c;
            view.programId = metric.PW_Program__c;
            view.programName = metric.PW_Program__r?.Name;
            view.description = metric.PW_Description__c;
            view.showOnPortal = metric.PW_Show_On_Portal__c;
            view.active = metric.PW_Active__c;
            view.entryCount = totals.countOf(metric.Id);
            view.totalThisYear = totals.amountOf(metric.Id);
            views.add(view);
        }
        return views;
    }

    /**
     * The first day of the org's current year, from the setting Year Starts In Month.
     * @return the first day
     */
    @TestVisible
    private static Date thisYearStart() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return yearStart(Date.today(), settings?.PW_Fiscal_Year_Start_Month__c?.intValue());
    }

    /**
     * The first day of the org's year that holds a date.
     * @param today the date
     * @param startMonth the month the year starts in, 1 to 12; anything else means January
     * @return the first day of that year
     */
    @TestVisible
    private static Date yearStart(Date today, Integer startMonth) {
        Integer month = MONTHS.contains(startMonth) ? startMonth : 1;
        Integer year = today.month() >= month ? today.year() : today.year() - 1;
        return Date.newInstance(year, month, 1);
    }

    private void checkProgram(Id programId) {
        if (programId != null && selector.selectPrograms(new Set<Id>{ programId }).isEmpty()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The program is not visible');
        }
    }

    private static PW_Impact_Metric__c toRecord(PW_ImpactMetricDraftDto draft) {
        return new PW_Impact_Metric__c(
            Id = draft.metricId,
            Name = draft.name.trim(),
            PW_Unit__c = draft.unit.trim(),
            PW_Program__c = draft.programId,
            PW_Description__c = draft.description,
            PW_Show_On_Portal__c = draft.showOnPortal == true,
            PW_Active__c = draft.active != false
        );
    }

    private static void upsertMetric(PW_Impact_Metric__c record) {
        try {
            Database.upsert(record, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw translate(error);
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private static void validate(PW_ImpactMetricDraftDto draft) {
        if (
            draft == null ||
            !fits(draft.name, NAME_MAX) ||
            !fits(draft.unit, UNIT_MAX) ||
            !fitsOptional(draft.description)
        ) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The metric needs a name and unit that fit');
        }
    }

    private static Boolean fits(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.trim().length() <= maxLength;
    }

    private static Boolean fitsOptional(String value) {
        return value == null || value.length() <= TEXT_MAX;
    }

    private static PW_Exception translate(DmlException error) {
        StatusCode code = error.getDmlType(0);
        if (PW_ImpactOutcomesSystem.isAccessError(code)) {
            return PW_Exception.notAuthorized(error.getMessage());
        }
        String key = code == StatusCode.ENTITY_IS_DELETED ? LABEL_NOT_FOUND : PW_Exception.LABEL_VALIDATION;
        return PW_Exception.validation(key, error.getMessage());
    }

    /**
     * Entry counts (all time) and amounts (this year) per metric, from monthly totals.
     */
    private class Totals {
        private final Map<Id, Integer> counts = new Map<Id, Integer>();
        private final Map<Id, Decimal> amounts = new Map<Id, Decimal>();

        Totals(Date yearStart, List<AggregateResult> rows) {
            for (AggregateResult row : rows) {
                Id metricId = (Id) row.get('metricId');
                counts.put(metricId, countOf(metricId) + (Integer) row.get('entries'));
                Date month = Date.newInstance((Integer) row.get('yr'), (Integer) row.get('mo'), 1);
                if (month >= yearStart) {
                    amounts.put(metricId, amountOf(metricId) + (Decimal) row.get('amount'));
                }
            }
        }

        Integer countOf(Id metricId) {
            return counts.get(metricId) ?? 0;
        }

        Decimal amountOf(Id metricId) {
            return amounts.get(metricId) ?? 0;
        }
    }
}
