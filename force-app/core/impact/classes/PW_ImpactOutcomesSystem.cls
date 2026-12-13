/**
 * Record access for the shift lead side of the Outcomes part: the active Impact Metrics a lead may
 * log, and saving the Impact Entries a lead logs for shifts they lead. Also holds EntryPlan, the
 * entry rules both the staff and lead paths apply; it reads and writes nothing itself.
 *
 * Why system mode and without sharing: these operations are called from the portal through
 * PW_GuestImpactResource, where the site guest user holds no object permissions and no sharing by
 * design (see the guest-safe endpoint standards). The resource has already resolved the session
 * through PW_IdentityResolver and checked the lead scope; this class checks the scope again, fails
 * closed, and limits every write to shifts whose Lead Volunteer is the resolved Contact. Ids from
 * the client are used only after they are matched to those shifts or to metrics, and the Program
 * and Event of each entry come from the metric and the shift, never from the client. Only
 * PW_ImpactOutcomesService calls this class, and it returns DTOs, never records.
 */
public without sharing class PW_ImpactOutcomesSystem {
    @TestVisible
    private static final Integer MAX_LEAD_ENTRIES = 20;
    @TestVisible
    private static final Integer MAX_STAFF_ENTRIES = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    @TestVisible
    private static final String LABEL_NOT_YOUR_SHIFT = 'PW_Error_Hrs_Not_Your_Shift';
    @TestVisible
    private static final String LABEL_INACTIVE = 'PW_Error_Imp_Metric_Inactive';
    @TestVisible
    private static final String LABEL_NEGATIVE = 'PW_Error_Imp_Negative_Value';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final Integer NOTE_MAX = 255;
    private static final Integer MAX_METRICS = 2000;

    /**
     * Who logged the entries, which decides whose Ids an entry may carry.
     */
    public enum Source {
        /** Staff in user mode: the entry's own Program and Event are taken. */
        STAFF,
        /** A shift lead from the portal: Program and Event come only from the metric and the shift. */
        LEAD
    }

    /**
     * The active metrics a lead may log, without totals (the lead's wizard shows only names and
     * units, so entryCount and totalThisYear are 0).
     * @param identity the resolved portal identity; must hold the lead scope
     * @return the active metrics in name order
     */
    public List<PW_ImpactMetricViewDto> listActiveMetrics(PW_Identity identity) {
        requireLead(identity);
        List<PW_Impact_Metric__c> metrics = [
            SELECT
                Id,
                Name,
                PW_Unit__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Description__c,
                PW_Show_On_Portal__c,
                PW_Active__c
            FROM PW_Impact_Metric__c
            WHERE PW_Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_METRICS
        ];
        return PW_ImpactOutcomesService.toViews(metrics, new List<AggregateResult>());
    }

    /**
     * Saves the outcomes a lead logs. Every entry must name a shift the lead leads, or the whole
     * call is refused; data problems fail only their own entry.
     * @param identity the resolved portal identity; must hold the lead scope
     * @param entries at most 20 entries
     * @return one result per entry, in order
     */
    public List<PW_RecordResultDto> logLedImpact(PW_Identity identity, List<PW_ImpactEntryInputDto> entries) {
        requireLead(identity);
        EntryPlan plan = new EntryPlan(entries, Source.LEAD);
        Id contactId = identity.contactId;
        Set<Id> shiftIds = plan.shiftIds;
        plan.shifts = new Map<Id, PW_Shift__c>(
            [
                SELECT Id, PW_Event__c, PW_Role__r.PW_Program__c, PW_Event__r.PW_Program__c
                FROM PW_Shift__c
                WHERE Id IN :shiftIds AND PW_Lead_Contact__c = :contactId
                WITH SYSTEM_MODE
            ]
        );
        for (PW_ImpactEntryInputDto entry : entries) {
            if (!plan.shifts.containsKey(entry?.shiftId)) {
                throw PW_Exception.validation(LABEL_NOT_YOUR_SHIFT, 'An entry names a shift the lead does not lead');
            }
        }
        Set<Id> metricIds = plan.metricIds;
        plan.metrics = new Map<Id, PW_Impact_Metric__c>(
            [SELECT Id, PW_Program__c, PW_Active__c FROM PW_Impact_Metric__c WHERE Id IN :metricIds WITH SYSTEM_MODE]
        );
        List<PW_Impact_Entry__c> records = plan.build();
        return plan.results(
            records.isEmpty()
                ? new List<Database.SaveResult>()
                : Database.insert(records, false, AccessLevel.SYSTEM_MODE)
        );
    }

    /**
     * Says whether a save error means the user may not write the record.
     * @param code the status code
     * @return true for an access error
     */
    public static Boolean isAccessError(StatusCode code) {
        return code == StatusCode.INSUFFICIENT_ACCESS_OR_READONLY ||
            code == StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY;
    }

    private static void requireLead(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_LEAD)) {
            throw PW_Exception.notAuthorized('A lead session is required');
        }
    }

    /**
     * Turns logged entries into Impact Entry records and their save results into one RecordResult
     * per entry. A retired metric, a negative number, or a missing answer fails only its own
     * entry, and each entry's Program is the one given (staff only), else the metric's, the
     * shift's, or the event's. Reads and writes nothing: the caller fills the maps and saves.
     */
    public inherited sharing class EntryPlan {
        /** The metrics the entries name. */
        public final Set<Id> metricIds = new Set<Id>();
        /** The shifts the entries name. */
        public final Set<Id> shiftIds = new Set<Id>();
        /** The events the entries name. */
        public final Set<Id> eventIds = new Set<Id>();
        /** The metrics found, by Id. */
        public Map<Id, PW_Impact_Metric__c> metrics = new Map<Id, PW_Impact_Metric__c>();
        /** The shifts found, by Id, with their Role's and Event's Program. */
        public Map<Id, PW_Shift__c> shifts = new Map<Id, PW_Shift__c>();
        /** The events found, by Id, with their Program (staff only). */
        public Map<Id, PW_Event__c> events = new Map<Id, PW_Event__c>();

        private final List<PW_ImpactEntryInputDto> entries;
        private final Boolean fromStaff;
        private final List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        private final List<PW_RecordResultDto> pending = new List<PW_RecordResultDto>();

        /**
         * Checks the number of entries and collects the Ids they name.
         * @param entries the entries: at most 200 from staff, 20 from a lead
         * @param origin who logged them
         */
        public EntryPlan(List<PW_ImpactEntryInputDto> entries, Source origin) {
            checkSize(entries, origin == Source.STAFF ? MAX_STAFF_ENTRIES : MAX_LEAD_ENTRIES);
            this.entries = entries;
            this.fromStaff = origin == Source.STAFF;
            for (PW_ImpactEntryInputDto entry : entries) {
                metricIds.add(entry?.metricId);
                shiftIds.add(entry?.shiftId);
                eventIds.add(fromStaff ? entry?.eventId : null);
            }
            metricIds.remove(null);
            shiftIds.remove(null);
            eventIds.remove(null);
        }

        /**
         * Builds a record for every good entry and records the error of every bad one.
         * @return the records to insert, in entry order
         */
        public List<PW_Impact_Entry__c> build() {
            List<PW_Impact_Entry__c> records = new List<PW_Impact_Entry__c>();
            for (PW_ImpactEntryInputDto entry : entries) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = false;
                result.errorKey = problemWith(entry);
                results.add(result);
                if (result.errorKey == null) {
                    records.add(toRecord(entry));
                    pending.add(result);
                }
            }
            return records;
        }

        /**
         * One RecordResult per entry, after the insert.
         * @param saves the insert results, in the order build returned the records
         * @return the results, in entry order
         */
        public List<PW_RecordResultDto> results(List<Database.SaveResult> saves) {
            for (Integer i = 0; i < saves.size(); i++) {
                PW_RecordResultDto result = pending[i];
                result.success = saves[i].isSuccess();
                result.recordId = saves[i].getId();
                result.errorKey = result.success ? null : keyFor(saves[i].getErrors());
            }
            return results;
        }

        private PW_Impact_Entry__c toRecord(PW_ImpactEntryInputDto entry) {
            PW_Shift__c shift = shifts.get(entry.shiftId);
            PW_Event__c event = events.get(entry.eventId);
            List<Id> programs = new List<Id>{
                fromStaff ? entry.programId : null,
                metrics.get(entry.metricId).PW_Program__c,
                shift?.PW_Role__r?.PW_Program__c,
                fromStaff ? event?.PW_Program__c : shift?.PW_Event__r?.PW_Program__c
            };
            return new PW_Impact_Entry__c(
                PW_Impact_Metric__c = entry.metricId,
                PW_Amount__c = entry.value,
                PW_Date__c = entry.entryDate,
                PW_Shift__c = entry.shiftId,
                PW_Event__c = fromStaff ? entry.eventId : shift?.PW_Event__c,
                PW_Note__c = entry.note,
                PW_Program__c = firstSet(programs)
            );
        }

        private String problemWith(PW_ImpactEntryInputDto entry) {
            if (isIncomplete(entry)) {
                return PW_Exception.LABEL_VALIDATION;
            }
            PW_Impact_Metric__c metric = metrics.get(entry.metricId);
            if (
                metric == null ||
                !found(shifts.keySet(), entry.shiftId) ||
                !found(events.keySet(), fromStaff ? entry.eventId : null)
            ) {
                return LABEL_NOT_FOUND;
            }
            if (!metric.PW_Active__c) {
                return LABEL_INACTIVE;
            }
            return entry.value < 0 ? LABEL_NEGATIVE : null;
        }

        private Boolean isIncomplete(PW_ImpactEntryInputDto entry) {
            return entry?.value == null || entry.entryDate == null || (entry.note?.length() ?? 0) > NOTE_MAX;
        }

        private Boolean found(Set<Id> ids, Id value) {
            return value == null || ids.contains(value);
        }

        private Id firstSet(List<Id> candidates) {
            for (Id candidate : candidates) {
                if (candidate != null) {
                    return candidate;
                }
            }
            return null;
        }
    }

    private static void checkSize(List<PW_ImpactEntryInputDto> entries, Integer maxItems) {
        if (entries == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No entries');
        }
        if (entries.size() > maxItems) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than ' + maxItems + ' entries');
        }
    }

    private static String keyFor(List<Database.Error> errors) {
        return isAccessError(errors[0].getStatusCode())
            ? PW_Exception.LABEL_NOT_AUTHORIZED
            : PW_Exception.LABEL_VALIDATION;
    }
}
