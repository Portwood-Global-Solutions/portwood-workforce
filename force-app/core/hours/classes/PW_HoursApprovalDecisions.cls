/**
 * Checks one hours decision and turns it into changes to Assignments and Time Entries, then into
 * one result per line in the order asked. A line already approved or rejected is answered
 * PW_Error_Hrs_Already_Decided and left alone.
 */
public with sharing class PW_HoursApprovalDecisions {
    private static final String APPROVED = 'Approved';
    private static final String REJECTED = 'Rejected';
    private static final String PENDING = 'Pending';
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final Integer MAX_LINES = 200;
    private static final Integer MAX_NOTE = 255;

    private final PW_HoursDecisionDto decision;
    private final Map<Id, SObject> changes = new Map<Id, SObject>();
    private final Map<Id, String> errors = new Map<Id, String>();
    private final Map<Id, Id> people = new Map<Id, Id>();

    /** The Assignments the decision names. */
    public final Set<Id> assignmentIds = new Set<Id>();
    /** The Time Entries the decision names. */
    public final Set<Id> entryIds = new Set<Id>();

    /**
     * Checks the decision: 200 lines at most, each an Assignment or a Time Entry; Approved or
     * Rejected; a note for a rejection; adjusted hours above zero and within a day.
     * @param decision the decision
     */
    public PW_HoursApprovalDecisions(PW_HoursDecisionDto decision) {
        check(decision);
        this.decision = decision;
        for (Id recordId : decision.recordIds) {
            SObjectType kind = recordId?.getSObjectType();
            require(kind == PW_Assignment__c.SObjectType || kind == PW_Time_Entry__c.SObjectType, LABEL_VALIDATION);
            (kind == PW_Assignment__c.SObjectType ? assignmentIds : entryIds).add(recordId);
        }
    }

    /**
     * Decides shift hours.
     * @param found the Assignments read
     * @param approverId the staff member deciding, or null for a shift lead
     */
    public void decideShiftHours(List<PW_Assignment__c> found, Id approverId) {
        for (PW_Assignment__c shift : found) {
            if (shift.PW_Hours_Status__c != null && shift.PW_Hours_Status__c != PENDING) {
                errors.put(shift.Id, 'PW_Error_Hrs_Already_Decided');
                continue;
            }
            people.put(shift.Id, shift.PW_Contact__c);
            changes.put(
                shift.Id,
                new PW_Assignment__c(
                    Id = shift.Id,
                    PW_Hours__c = decision.adjustedHours ?? shift.PW_Hours__c,
                    PW_Hours_Status__c = decision.outcome,
                    PW_Hours_Approved_By__c = approverId,
                    PW_Hours_Approved_On__c = Datetime.now(),
                    PW_Hours_Rejection_Reason__c = noteIfRejected()
                )
            );
        }
    }

    /**
     * Decides Time Entries.
     * @param found the Time Entries read
     * @param approverId the staff member deciding
     */
    public void decideTimeEntries(List<PW_Time_Entry__c> found, Id approverId) {
        for (PW_Time_Entry__c entry : found) {
            if (entry.PW_Status__c != PENDING) {
                errors.put(entry.Id, 'PW_Error_Hrs_Already_Decided');
                continue;
            }
            people.put(entry.Id, entry.PW_Contact__c);
            changes.put(
                entry.Id,
                new PW_Time_Entry__c(
                    Id = entry.Id,
                    PW_Hours__c = decision.adjustedHours ?? entry.PW_Hours__c,
                    PW_Status__c = decision.outcome,
                    PW_Approved_By__c = approverId,
                    PW_Approved_On__c = Datetime.now(),
                    PW_Rejection_Reason__c = noteIfRejected()
                )
            );
        }
    }

    /**
     * The changes to save, Assignments first.
     * @return the changes
     */
    public List<SObject> changes() {
        List<SObject> ordered = new List<SObject>();
        List<SObject> later = new List<SObject>();
        for (SObject change : changes.values()) {
            (change instanceof PW_Assignment__c ? ordered : later).add(change);
        }
        ordered.addAll(later);
        return ordered;
    }

    /**
     * One result per line, in the order asked.
     * @param saved the save results, in the order of changes()
     * @return the results
     */
    public List<PW_RecordResultDto> results(List<Database.SaveResult> saved) {
        List<SObject> ordered = changes();
        for (Integer index = 0; index < saved.size(); index++) {
            if (!saved[index].isSuccess()) {
                errors.put(ordered[index].Id, LABEL_VALIDATION);
                people.remove(ordered[index].Id);
            }
        }
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id recordId : decision.recordIds) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = recordId;
            result.errorKey = changes.containsKey(recordId)
                ? errors.get(recordId)
                : errors.get(recordId) ?? 'PW_Error_Not_Found';
            result.success = result.errorKey == null;
            results.add(result);
        }
        return results;
    }

    /**
     * The people whose hours were decided, for their totals.
     * @return the people
     */
    public List<Id> decidedPeople() {
        return new List<Id>(new Set<Id>(people.values()));
    }

    /**
     * Says whether the decision approves hours, which may earn awards.
     * @return true for an approval
     */
    public Boolean approves() {
        return decision.outcome == APPROVED;
    }

    private static void check(PW_HoursDecisionDto decision) {
        require(decision?.recordIds?.isEmpty() == false, LABEL_VALIDATION);
        if (decision.recordIds.size() > MAX_LINES) {
            throw PW_Exception.validation('PW_Error_Too_Many', 'More than 200 lines');
        }
        require(decision.outcome == APPROVED || decision.outcome == REJECTED, LABEL_VALIDATION);
        if (decision.outcome == REJECTED && String.isBlank(decision.note)) {
            throw PW_Exception.validation('PW_Error_Hrs_Reason_Needed', 'A rejection needs a note');
        }
        require(decision.note == null || decision.note.trim().length() <= MAX_NOTE, LABEL_VALIDATION);
        require(decision.adjustedHours == null || decision.adjustedHours > 0, LABEL_VALIDATION);
        if (decision.adjustedHours != null && decision.adjustedHours > PW_HoursApprovalItems.dailyLimit()) {
            throw PW_Exception.validation('PW_Error_Hrs_Hours_Too_High', 'More hours than fit in one day');
        }
    }

    private String noteIfRejected() {
        return decision.outcome == REJECTED ? decision.note.trim() : null;
    }

    private static void require(Boolean condition, String labelKey) {
        if (condition != true) {
            throw PW_Exception.validation(labelKey, 'The decision is not valid');
        }
    }
}
