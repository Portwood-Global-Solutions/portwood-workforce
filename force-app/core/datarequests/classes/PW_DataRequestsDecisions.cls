/**
 * Staff decisions on data requests for PW_DataRequestsRequestsService (decideDataRequests).
 *
 * Data Requests are never shared, and a coordinator does not own the requests made in the portal
 * (A23). So the caller must be able to edit Data Requests (a describe check: coordinators and
 * admins), the requests are read in user mode (coordinators have View All), and the decisions are
 * saved through PW_DataRequestsRequestsSystem.
 *
 * Approving completes a request (Completed On today, Handled By the caller): a copy or a
 * correction emails the person (PW_DataRequestsDecisionEmails); a deletion anonymizes the person
 * through PW_DataRequestsAnonymizeSystem and sends nothing, because the address is gone. When
 * signed waivers were kept, the row still succeeds, says PW_Error_Drq_Waiver_Hold, and the
 * request's notes say so. Declining needs a note, which is added to the request's notes and
 * emailed. Each request succeeds or fails on its own.
 */
public with sharing class PW_DataRequestsDecisions {
    /** The outcome that approves requests. */
    public static final String APPROVED = 'Approved';
    /** The outcome that declines requests. */
    public static final String DECLINED = 'Declined';
    private static final String COMPLETED = 'Completed';
    private static final Integer MAX_NOTE = 1000;
    private static final Integer MAX_NOTES = 4000;

    private final PW_DataRequestsRequestsSelector selector;
    private final Map<Id, String> failureOf = new Map<Id, String>();
    private final Map<Id, String> warningOf = new Map<Id, String>();
    private final PW_DataRequestsDecisionEmails emails = new PW_DataRequestsDecisionEmails();

    /**
     * Builds the helper.
     * @param selector the Requests selector
     */
    public PW_DataRequestsDecisions(PW_DataRequestsRequestsSelector selector) {
        this.selector = selector;
    }

    /**
     * Approves or declines data requests.
     * @param decision the requests, Approved or Declined, and a note (needed to decline)
     * @return one result per request, in the order given
     */
    public List<PW_RecordResultDto> decide(PW_DataRequestDecisionDto decision) {
        if (!Schema.SObjectType.PW_Data_Request__c.isUpdateable()) {
            throw PW_Exception.notAuthorized('Only staff who may edit data requests decide them');
        }
        check(decision);
        List<PW_Data_Request__c> open = openRequests(decision.requestIds);
        List<PW_Data_Request__c> changes = decision.outcome == APPROVED
            ? approve(open)
            : decline(open, decision.note.trim());
        List<Database.SaveResult> saved = PW_DataRequestsRequestsSystem.saveDecisions(changes);
        for (Integer i = 0; i < saved.size(); i++) {
            if (!saved[i].isSuccess()) {
                failureOf.put(changes[i].Id, PW_Exception.LABEL_VALIDATION);
                emails.drop(changes[i].Id);
            }
        }
        emails.send();
        return results(decision.requestIds);
    }

    private static void check(PW_DataRequestDecisionDto decision) {
        if (decision?.requestIds == null) {
            throw invalid();
        }
        PW_DataRequestsRequestsService.requireAtMost(decision.requestIds.size());
        String note = decision.note == null ? '' : decision.note;
        Boolean complete = decision.outcome == APPROVED || (decision.outcome == DECLINED && String.isNotBlank(note));
        if (!complete || note.length() > MAX_NOTE) {
            throw invalid();
        }
    }

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The decision failed a check');
    }

    // The requests that can still be decided. Ones the caller cannot see are Not Found; ones
    // already Completed or Declined fail Validation.
    private List<PW_Data_Request__c> openRequests(List<Id> requestIds) {
        Map<Id, PW_Data_Request__c> found = new Map<Id, PW_Data_Request__c>(
            selector.requestsByIds(new Set<Id>(requestIds))
        );
        List<PW_Data_Request__c> open = new List<PW_Data_Request__c>();
        for (PW_Data_Request__c request : found.values()) {
            if (PW_DataRequestsRequestsService.CLOSED_STATUSES.contains(request.PW_Status__c)) {
                failureOf.put(request.Id, PW_Exception.LABEL_VALIDATION);
            } else {
                open.add(request);
            }
        }
        for (Id requestId : requestIds) {
            if (!found.containsKey(requestId)) {
                failureOf.put(requestId, PW_DataRequestsRequestsService.LABEL_NOT_FOUND);
            }
        }
        return open;
    }

    private List<PW_Data_Request__c> approve(List<PW_Data_Request__c> open) {
        Map<Id, PW_AnonymizeResultDto> anonymized = anonymizeFor(open);
        List<PW_Data_Request__c> changes = new List<PW_Data_Request__c>();
        for (PW_Data_Request__c request : open) {
            PW_Data_Request__c change = finished(request.Id, COMPLETED);
            if (request.PW_Request_Type__c != PW_DataRequestsRequestsService.KIND_DELETE) {
                emails.addApproved(request);
                changes.add(change);
            } else if (deleted(request, anonymized.get(request.PW_Contact__c), change)) {
                changes.add(change);
            }
        }
        return changes;
    }

    // Completes an approved deletion once the person is anonymized; false when that failed.
    private Boolean deleted(PW_Data_Request__c request, PW_AnonymizeResultDto result, PW_Data_Request__c change) {
        if (result?.anonymized == false) {
            failureOf.put(request.Id, PW_Exception.LABEL_VALIDATION);
            return false;
        }
        change.PW_Requester_Email__c = null;
        if (result?.errorKey == PW_DataRequestsRequestsService.LABEL_WAIVER_HOLD) {
            warningOf.put(request.Id, result.errorKey);
            String holdNote = PW_Exception.labelOrNull(result.errorKey);
            change.PW_Notes__c = withNote(request.PW_Notes__c, holdNote == null ? result.errorKey : holdNote);
        }
        return true;
    }

    // Anonymizes the people the open Delete My Data requests are about.
    private static Map<Id, PW_AnonymizeResultDto> anonymizeFor(List<PW_Data_Request__c> open) {
        Set<Id> people = new Set<Id>();
        for (PW_Data_Request__c request : open) {
            if (request.PW_Request_Type__c == PW_DataRequestsRequestsService.KIND_DELETE) {
                people.add(request.PW_Contact__c);
            }
        }
        people.remove(null);
        return PW_DataRequestsAnonymizeSystem.anonymize(people);
    }

    private List<PW_Data_Request__c> decline(List<PW_Data_Request__c> open, String note) {
        List<PW_Data_Request__c> changes = new List<PW_Data_Request__c>();
        for (PW_Data_Request__c request : open) {
            PW_Data_Request__c change = finished(request.Id, DECLINED);
            change.PW_Notes__c = withNote(request.PW_Notes__c, note);
            changes.add(change);
            emails.addDeclined(request, note);
        }
        return changes;
    }

    private static PW_Data_Request__c finished(Id requestId, String status) {
        return new PW_Data_Request__c(
            Id = requestId,
            PW_Status__c = status,
            PW_Completed_On__c = Date.today(),
            PW_Handled_By__c = UserInfo.getUserId()
        );
    }

    // Adds a note after any notes the request already has, within the field's length.
    private static String withNote(String notes, String note) {
        String joined = String.isBlank(notes) ? note : notes + '\n\n' + note;
        return joined.abbreviate(MAX_NOTES);
    }

    private List<PW_RecordResultDto> results(List<Id> requestIds) {
        List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
        for (Id requestId : requestIds) {
            PW_RecordResultDto answer = new PW_RecordResultDto();
            answer.recordId = requestId;
            answer.success = !failureOf.containsKey(requestId);
            answer.errorKey = answer.success ? warningOf.get(requestId) : failureOf.get(requestId);
            answers.add(answer);
        }
        return answers;
    }
}
