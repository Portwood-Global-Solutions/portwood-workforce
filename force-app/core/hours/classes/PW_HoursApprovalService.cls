/**
 * The Approval part of the Hours service (score/contracts/hours.yaml): staff list and decide hours
 * waiting for approval, and a shift lead does the same for the shifts they lead when Who Approves
 * Hours is Shift Lead. Staff operations run in user mode through PW_HoursApprovalSelector. Lead
 * operations take the identity PW_IdentityResolver resolved, refuse one without the lead scope,
 * and touch only hours on shifts that identity leads, through PW_HoursApprovalSystem. After a
 * decision the people's totals are brought up to date and approved hours are checked for awards.
 */
public with sharing class PW_HoursApprovalService implements PW_IHoursApprovalService {
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final String LABEL_NOT_YOUR_SHIFT = 'PW_Error_Hrs_Not_Your_Shift';
    private static final String SHIFT_LEAD = 'Shift Lead';

    private final PW_HoursApprovalSelector selector = new PW_HoursApprovalSelector();
    private final PW_HoursApprovalSystem data = new PW_HoursApprovalSystem();

    /**
     * Hours waiting for staff approval, with lines that look wrong flagged.
     * @param filter which hours: days, programs, one shift, and whether only flagged lines
     * @return shift hours, then Time Entries, oldest first
     */
    public List<PW_HoursApprovalItemDto> listHoursForApproval(PW_HoursQueueFilterDto filter) {
        require(filter != null, LABEL_VALIDATION);
        require(
            filter.range == null ||
            (filter.range.startDate != null &&
            filter.range.endDate != null &&
            filter.range.startDate <= filter.range.endDate),
            LABEL_VALIDATION
        );
        require(filter.shiftId == null || filter.shiftId.getSObjectType() == PW_Shift__c.SObjectType, LABEL_VALIDATION);
        List<PW_HoursApprovalItemDto> items = new List<PW_HoursApprovalItemDto>();
        try {
            for (PW_Assignment__c shift : selector.selectWaitingShiftHours(filter)) {
                items.add(PW_HoursApprovalItems.shiftItem(shift));
            }
            for (PW_Time_Entry__c entry : selector.selectWaitingTimeEntries(filter)) {
                items.add(PW_HoursApprovalItems.entryItem(entry));
            }
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
        return filter.flaggedOnly == true ? PW_HoursApprovalItems.flaggedOf(items) : items;
    }

    /**
     * Approve or reject hours, from the Approve hours wizard or a Flow.
     * @param decision the lines, the outcome, adjusted hours, and the note
     * @return one result per line, in the order asked
     */
    public List<PW_RecordResultDto> decideHours(PW_HoursDecisionDto decision) {
        PW_HoursApprovalDecisions decisions = new PW_HoursApprovalDecisions(decision);
        Id approverId = UserInfo.getUserId();
        try {
            if (!decisions.assignmentIds.isEmpty()) {
                decisions.decideShiftHours(selector.selectShiftHoursToDecide(decisions.assignmentIds), approverId);
            }
            if (!decisions.entryIds.isEmpty()) {
                decisions.decideTimeEntries(selector.selectTimeEntriesToDecide(decisions.entryIds), approverId);
            }
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
        List<PW_RecordResultDto> results = decisions.results(saveAll(decisions.changes()));
        afterDecision(decisions);
        return results;
    }

    /**
     * Hours waiting on a shift the signed-in lead leads, when leads may approve its hours.
     * @param identity the signed-in lead
     * @param shiftId the shift
     * @return the shift hours waiting
     */
    public List<PW_HoursApprovalItemDto> listLedHoursForApproval(PW_Identity identity, Id shiftId) {
        Id leadId = signedInLead(identity);
        require(shiftId?.getSObjectType() == PW_Shift__c.SObjectType, LABEL_VALIDATION);
        PW_Shift__c shift = data.ledShift(shiftId);
        if (shift == null || shift.PW_Lead_Contact__c != leadId) {
            throw PW_Exception.validation(LABEL_NOT_YOUR_SHIFT, 'Not a shift this person leads');
        }
        requireLeadsApprove(shift.PW_Role__r?.PW_Program__r);
        List<PW_HoursApprovalItemDto> items = new List<PW_HoursApprovalItemDto>();
        for (PW_Assignment__c hours : data.waitingOnShift(shift.Id)) {
            items.add(PW_HoursApprovalItems.shiftItem(hours));
        }
        return items;
    }

    /**
     * A lead approves or rejects hours on shifts they lead, when leads may approve their hours.
     * Nothing changes unless every line is on a shift the lead leads.
     * @param identity the signed-in lead
     * @param decision the lines, the outcome, adjusted hours, and the note
     * @return one result per line, in the order asked
     */
    public List<PW_RecordResultDto> decideLedHours(PW_Identity identity, PW_HoursDecisionDto decision) {
        Id leadId = signedInLead(identity);
        PW_HoursApprovalDecisions decisions = new PW_HoursApprovalDecisions(decision);
        if (!decisions.entryIds.isEmpty()) {
            throw PW_Exception.validation(LABEL_NOT_YOUR_SHIFT, 'Time Entries are not on a shift');
        }
        List<PW_Assignment__c> found = data.ledShiftHours(decisions.assignmentIds);
        for (PW_Assignment__c hours : found) {
            if (hours.PW_Shift__r?.PW_Lead_Contact__c != leadId) {
                throw PW_Exception.validation(LABEL_NOT_YOUR_SHIFT, 'Not a shift this person leads');
            }
            requireLeadsApprove(hours.PW_Shift__r.PW_Role__r?.PW_Program__r);
        }
        decisions.decideShiftHours(found, null);
        List<PW_RecordResultDto> results = decisions.results(data.saveDecisions(decisions.changes()));
        afterDecision(decisions);
        return results;
    }

    private static void afterDecision(PW_HoursApprovalDecisions decisions) {
        List<Id> people = decisions.decidedPeople();
        if (people.isEmpty()) {
            return;
        }
        PW_HoursServices.entry().recalculateTotals(people);
        if (decisions.approves()) {
            PW_RecognitionServices.awards().evaluateAwards(people);
        }
    }

    private static void requireLeadsApprove(PW_Program__c program) {
        if (PW_HoursApprovalItems.whoApproves(program) != SHIFT_LEAD) {
            throw PW_Exception.validation('PW_Error_Feature_Off', 'Leads do not approve these hours');
        }
    }

    private static Id signedInLead(PW_Identity identity) {
        if (identity?.contactId == null || !identity.hasScope(PW_Identity.SCOPE_LEAD)) {
            throw PW_Exception.notAuthorized('A signed-in lead is needed');
        }
        return identity.contactId;
    }

    private static List<Database.SaveResult> saveAll(List<SObject> changes) {
        try {
            return Database.update(changes, false, AccessLevel.USER_MODE);
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private static void require(Boolean condition, String labelKey) {
        if (condition != true) {
            throw PW_Exception.validation(labelKey, 'The request is not valid');
        }
    }
}
