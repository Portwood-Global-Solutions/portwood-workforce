/**
 * Approves, waitlists, or declines applications in user mode, one result per application.
 *
 * Submitted, In Review, and Waitlisted applications can be decided; an Approved or Declined one,
 * or a Waitlisted one waitlisted again, answers PW_Error_Int_Already_Decided while the rest go on.
 * Approving someone whose Volunteer Status is Do Not Place answers PW_Error_Int_Do_Not_Place: that
 * application stays as it was and sends nothing. Making approved people Active, enrolling them in
 * screening, and the emails are in PW_IntakeApplicationsFollowUp. mergeIntoContactId moves exactly
 * one application to a Contact that already exists before it is decided; with more, the call is
 * refused with PW_Error_Validation before anything changes.
 */
public inherited sharing class PW_IntakeApplicationsDecisions {
    /** The most applications one call decides. */
    public static final Integer MAX_ITEMS = PW_IntakeApplicationsDecisionChecks.MAX_ITEMS;
    private static final String NOT_FOUND = 'PW_Error_Not_Found';

    private final PW_IntakeApplicationsSelector selector;
    private final Map<Id, PW_RecordResultDto> resultById = new Map<Id, PW_RecordResultDto>();
    private final List<PW_Application__c> decided = new List<PW_Application__c>();

    /**
     * Builds the decisions with a selector.
     * @param selector the reads
     */
    public PW_IntakeApplicationsDecisions(PW_IntakeApplicationsSelector selector) {
        this.selector = selector;
    }

    /**
     * Decides the applications.
     * @param decision the applications, the outcome, the note, and an optional Contact to move to
     * @return one result per application, in the order given
     */
    public List<PW_RecordResultDto> decide(PW_ReviewDecisionDto decision) {
        PW_IntakeApplicationsDecisionChecks.check(decision);
        if (!Schema.SObjectType.PW_Application__c.isUpdateable()) {
            throw PW_Exception.notAuthorized('The user cannot decide applications');
        }
        Contact mergeInto = decision.mergeIntoContactId == null ? null : mergeTarget(decision);
        sortOut(selector.forDecision(new Set<Id>(decision.applicationIds)), decision.outcome, mergeInto);
        PW_IntakeApplicationsFollowUp followUp = new PW_IntakeApplicationsFollowUp(
            decision.outcome,
            String.isBlank(decision.note) ? null : decision.note.trim(),
            new PW_IntakeApplicationsFollowUp.UserStore(selector)
        );
        save(followUp);
        followUp.run(decided);
        return inOrder(decision.applicationIds);
    }

    private Contact mergeTarget(PW_ReviewDecisionDto decision) {
        Contact target = decision.applicationIds.size() == 1 ? selector.contactById(decision.mergeIntoContactId) : null;
        if (target == null) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'Move exactly one application, to a Contact you can see'
            );
        }
        return target;
    }

    private void sortOut(List<PW_Application__c> applications, String outcome, Contact mergeInto) {
        for (PW_Application__c application : applications) {
            if (mergeInto != null) {
                application.PW_Contact__c = mergeInto.Id;
                application.PW_Contact__r = mergeInto;
            }
            String refusal = PW_IntakeApplicationsDecisionChecks.refusalFor(application, outcome);
            if (refusal == null) {
                decided.add(application);
            } else {
                resultById.put(application.Id, failed(application.Id, refusal));
            }
        }
    }

    private void save(PW_IntakeApplicationsFollowUp followUp) {
        List<PW_Application__c> changes = new List<PW_Application__c>();
        for (PW_Application__c application : decided) {
            changes.add(followUp.decided(application));
        }
        List<Database.SaveResult> saved = Database.update(changes, false, AccessLevel.USER_MODE);
        List<PW_Application__c> kept = new List<PW_Application__c>();
        for (Integer i = 0; i < saved.size(); i++) {
            Id applicationId = changes[i].Id;
            resultById.put(
                applicationId,
                saved[i].isSuccess() ? succeeded(applicationId) : failed(applicationId, null)
            );
            if (saved[i].isSuccess()) {
                kept.add(decided[i]);
            }
        }
        decided.clear();
        decided.addAll(kept);
    }

    private List<PW_RecordResultDto> inOrder(List<Id> applicationIds) {
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id applicationId : applicationIds) {
            PW_RecordResultDto result = resultById.get(applicationId);
            results.add(result == null ? failed(applicationId, NOT_FOUND) : result);
        }
        return results;
    }

    private static PW_RecordResultDto succeeded(Id recordId) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = recordId;
        result.success = true;
        return result;
    }

    private static PW_RecordResultDto failed(Id recordId, String errorKey) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = recordId;
        result.success = false;
        result.errorKey = errorKey == null ? PW_Exception.LABEL_UNEXPECTED : errorKey;
        return result;
    }
}
