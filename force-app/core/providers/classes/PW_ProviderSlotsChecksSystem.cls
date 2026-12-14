/**
 * The Background Check work only Portwood itself may do: save checks and their Outgoing Provider
 * Requests, write the fields no person sets (Package, Provider, Request ID, and Pre-Adverse Notice
 * Sent On), and store the results an adapter sends back.
 *
 * Why system mode and without sharing: those fields are read-only for every permission set
 * (systemManaged in the score), and Status and Person change only with PW_ProviderSlotsGuard on
 * (A32, RT-27), so no person can forge a Correlation ID, order a check without its own consent, or
 * move the start of the adverse-action waiting period. `PW_ProviderSlotsChecksService` calls `save`
 * only for checks the safety officer may create and can see, and nothing here publishes: each order
 * is an Outgoing Provider Request (Action Order), which the outbox's change-event trigger sends
 * (A33). An adapter's results come in as the user the adapter runs as, who never holds Background
 * Check access; the service lets only a holder of the `PW_Provider_Intake` custom permission reach
 * `recordResults`, and a result is stored only when its Correlation ID matches an open request and
 * its status is an allowed next step. Each request carries only the check's own Id and package name.
 */
public without sharing class PW_ProviderSlotsChecksSystem {
    private static final String SLOT = 'Background Check';
    private static final String ACTION_ORDER = 'Order';
    private static final String STATUS_REQUESTED = 'Requested';
    private static final String STATUS_REVIEW = 'Needs Review';
    private static final Set<String> NEXT_STEPS = new Set<String>{
        'In Progress',
        'Clear',
        STATUS_REVIEW,
        'Not Eligible',
        'Cancelled',
        'Expired'
    };
    /** The statuses an open check may move to; a check in any other status takes no result. */
    private static final Map<String, Set<String>> NEXT_BY_STATUS = new Map<String, Set<String>>{
        STATUS_REQUESTED => NEXT_STEPS,
        'In Progress' => NEXT_STEPS
    };
    private static final String LABEL_REPLAYED = 'PW_Error_Prv_Replayed_Result';
    private static final String LABEL_UNKNOWN = 'PW_Error_Prv_Unknown_Request';
    private static final String LABEL_BAD_CHANGE = 'PW_Error_Prv_Bad_Status_Change';
    /** Why a result for a check still waiting on consent is refused. */
    private static final Map<String, String> REFUSAL_BY_STATUS = new Map<String, String>{
        'Consent Needed' => 'PW_Error_Prv_Consent_Missing'
    };
    /** For a check that is no longer open: the same status again is a replay, any other a bad change. */
    private static final Map<Boolean, String> CLOSED_REFUSAL = new Map<Boolean, String>{
        true => LABEL_REPLAYED,
        false => LABEL_BAD_CHANGE
    };
    private static final Map<Boolean, String> ERROR_BY_SAVED = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };

    /**
     * Writes the system-managed fields of new checks, which wait for consent, and orders the checks
     * whose own consent counts: each gets Status Requested, the adapter, a fresh Correlation ID as
     * its Request ID, and one Outgoing Provider Request (Action Order). Saved with the guard on;
     * nothing is published. The service saved the same checks in user mode first.
     * @param newChecks new checks, already saved, with their package and provider to write
     * @param toOrder saved checks to order
     * @param adapter the adapter that fills the slot
     * @return one entry per check ordered, in order
     */
    public static List<PW_ProviderRequestResultDto> save(
        List<PW_Background_Check__c> newChecks,
        List<PW_Background_Check__c> toOrder,
        String adapter
    ) {
        List<PW_Background_Check__c> rows = new List<PW_Background_Check__c>(newChecks);
        List<PW_ProviderRequestOutbox.Request> requests = new List<PW_ProviderRequestOutbox.Request>();
        List<PW_ProviderRequestResultDto> results = new List<PW_ProviderRequestResultDto>();
        for (PW_Background_Check__c check : toOrder) {
            PW_ProviderRequestOutbox.Request request = PW_ProviderRequestOutbox.request(
                    SLOT,
                    ACTION_ORDER,
                    new Map<String, Object>{ 'packageName' => check.PW_Package_Name__c }
                )
                .about(check.Id);
            requests.add(request);
            rows.add(
                new PW_Background_Check__c(
                    Id = check.Id,
                    PW_Status__c = STATUS_REQUESTED,
                    PW_Request_Id__c = request.correlationId,
                    PW_Provider__c = adapter
                )
            );
            results.add(requestResult(check.Id, request.correlationId));
        }
        if (rows.isEmpty()) {
            return results;
        }
        PW_ProviderSlotsGuard.turnOn();
        try {
            Database.update(rows, AccessLevel.SYSTEM_MODE);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        if (!requests.isEmpty()) {
            PW_ProviderRequestOutbox.save(requests);
        }
        return results;
    }

    /**
     * Builds the entry `requestBackgroundChecks` returns for one check.
     * @param checkId the check
     * @param requestKey its Correlation ID, or null when none was sent
     * @return the entry, not yet published
     */
    public static PW_ProviderRequestResultDto requestResult(Id checkId, String requestKey) {
        PW_ProviderRequestResultDto row = new PW_ProviderRequestResultDto();
        row.requestKey = requestKey;
        row.slot = SLOT;
        row.recordId = checkId;
        row.action = ACTION_ORDER;
        row.published = false;
        return row;
    }

    /**
     * Saves the day the pre-adverse notice went out.
     * @param checkId the check
     * @param sentOn the day
     */
    public static void saveNoticeSentOn(Id checkId, Date sentOn) {
        Database.update(
            new PW_Background_Check__c(Id = checkId, PW_Notice_Sent_On__c = sentOn),
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Stores provider results: status, dates, and the provider's reference only. A result is
     * stored only when its Correlation ID matches an open check, it names no other check, the
     * check has not already taken a result in this call, and its status is an allowed next step.
     * @param items the results, at most 200, already checked by the caller
     * @return the outcome per result, and the person's name for each check now needing review
     */
    public static Recorded recordResults(List<PW_BackgroundCheckResultDto> items) {
        return new Intake(items).run();
    }

    /**
     * Reads the active users who hold the Portwood Safety Officer group, so a Needs Review result
     * reaches them whoever the adapter runs as.
     * @return their user Ids
     */
    public static Set<Id> safetyOfficerIds() {
        Set<Id> userIds = new Set<Id>();
        for (PermissionSetAssignment assignment : [
            SELECT AssigneeId
            FROM PermissionSetAssignment
            WHERE PermissionSetGroup.DeveloperName = 'PW_Safety_Officer' AND Assignee.IsActive = TRUE
            WITH SYSTEM_MODE
            LIMIT 2000
        ]) {
            userIds.add(assignment.AssigneeId);
        }
        return userIds;
    }

    /** What `recordResults` did. */
    public class Recorded {
        /** One outcome per result, in order. */
        public List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        /** The person's name for each check whose result made it Needs Review. */
        public Map<Id, String> needsReview = new Map<Id, String>();
    }

    /** One call to recordResults. */
    private without sharing class Intake {
        private final List<PW_BackgroundCheckResultDto> items;
        private final Map<String, PW_Background_Check__c> byKey = new Map<String, PW_Background_Check__c>();
        private final Map<Id, String> names = new Map<Id, String>();
        private final Set<String> used = new Set<String>();
        private final Recorded recorded = new Recorded();
        private final List<PW_Background_Check__c> updates = new List<PW_Background_Check__c>();
        private final List<PW_RecordResultDto> updateRows = new List<PW_RecordResultDto>();

        private Intake(List<PW_BackgroundCheckResultDto> items) {
            this.items = items;
        }

        private Recorded run() {
            Set<String> keys = new Set<String>();
            for (PW_BackgroundCheckResultDto item : items) {
                keys.add(item?.requestKey);
            }
            keys.remove(null);
            for (PW_Background_Check__c check : [
                SELECT Id, PW_Status__c, PW_Request_Id__c, PW_Contact__r.Name
                FROM PW_Background_Check__c
                WHERE PW_Request_Id__c IN :keys
                WITH SYSTEM_MODE
                LIMIT 200
            ]) {
                byKey.put(check.PW_Request_Id__c, check);
                names.put(check.Id, check.PW_Contact__r?.Name);
            }
            for (PW_BackgroundCheckResultDto item : items) {
                judge(item);
            }
            List<Database.SaveResult> saved;
            PW_ProviderSlotsGuard.turnOn();
            try {
                saved = Database.update(updates, false, AccessLevel.SYSTEM_MODE);
            } finally {
                PW_ProviderSlotsGuard.turnOff();
            }
            for (Integer i = 0; i < saved.size(); i++) {
                updateRows[i].success = saved[i].isSuccess();
                updateRows[i].errorKey = ERROR_BY_SAVED.get(saved[i].isSuccess());
                if (saved[i].isSuccess() && updates[i].PW_Status__c == STATUS_REVIEW) {
                    recorded.needsReview.put(updates[i].Id, names.get(updates[i].Id));
                }
            }
            return recorded;
        }

        private void judge(PW_BackgroundCheckResultDto item) {
            PW_Background_Check__c check = byKey.get(item?.requestKey);
            String errorKey = matchRefusal(item, check) ?? contentRefusal(item, check);
            PW_RecordResultDto row = new PW_RecordResultDto();
            row.recordId = check?.Id;
            row.success = errorKey == null;
            row.errorKey = errorKey;
            recorded.outcomes.add(row);
            if (errorKey == null) {
                used.add(item.requestKey);
                updates.add(applied(check.Id, item));
                updateRows.add(row);
            }
        }

        private String matchRefusal(PW_BackgroundCheckResultDto item, PW_Background_Check__c check) {
            if (check == null || (item.checkId ?? check.Id) != check.Id) {
                return LABEL_UNKNOWN;
            }
            return used.contains(item.requestKey) ? LABEL_REPLAYED : REFUSAL_BY_STATUS.get(check.PW_Status__c);
        }

        // An allowed next step for the check's status, and a reference that fits the field.
        private String contentRefusal(PW_BackgroundCheckResultDto item, PW_Background_Check__c check) {
            Set<String> allowed = NEXT_BY_STATUS.get(check.PW_Status__c);
            if (allowed == null) {
                return CLOSED_REFUSAL.get(item.status == check.PW_Status__c);
            }
            if (!allowed.contains(item.status)) {
                return LABEL_BAD_CHANGE;
            }
            return (item.providerReference?.length() ?? 0) <= 255 ? null : PW_Exception.LABEL_VALIDATION;
        }

        private PW_Background_Check__c applied(Id checkId, PW_BackgroundCheckResultDto item) {
            PW_Background_Check__c change = new PW_Background_Check__c(
                Id = checkId,
                PW_Status__c = item.status,
                PW_Expires_On__c = item.expiresOn,
                PW_Provider_Ref__c = item.providerReference
            );
            if (item.status != 'In Progress') {
                Date completed = item.completedOn ?? Date.today();
                change.PW_Completed_On__c = Datetime.newInstance(completed, Time.newInstance(12, 0, 0, 0));
            }
            return change;
        }
    }
}
