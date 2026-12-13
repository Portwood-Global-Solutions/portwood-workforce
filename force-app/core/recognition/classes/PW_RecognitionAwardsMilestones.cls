/**
 * Milestone drafts and views for Recognition.saveMilestone and listMilestones (REC-001): the one
 * threshold a draft sets decides the Type.
 */
public inherited sharing class PW_RecognitionAwardsMilestones {
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final String LABEL_NO_THRESHOLD = 'PW_Error_Rec_No_Threshold';
    private static final Integer MAX_NAME = 80;
    private static final Decimal MAX_THRESHOLD = 100000000;
    private static final String TYPE_HOURS = 'Hours';
    private static final String TYPE_SHIFTS = 'Shifts';
    private static final String TYPE_YEARS = 'Years';
    private static final String TYPE_FIRST_SHIFT = 'First Shift';

    /**
     * Checks a draft and makes the record to save; a new milestone starts Active.
     * @param draft the draft
     * @return the milestone to insert, or to update when it has an Id
     * @throws PW_Exception PW_Error_Validation for a bad name, number, or Id, PW_Error_Rec_No_Threshold
     *   unless exactly one threshold is set
     */
    public static PW_Milestone__c recordOf(PW_MilestoneDraftDto draft) {
        String name = draft?.name?.trim();
        if (String.isBlank(name) || name.length() > MAX_NAME) {
            throw PW_Exception.validation(LABEL_VALIDATION, 'A milestone needs a name of 80 characters or fewer');
        }
        PW_Milestone__c milestone = thresholdOf(draft);
        milestone.Name = name;
        milestone.PW_Email_Award__c = draft.emailCertificate == true;
        if (draft.milestoneId == null) {
            milestone.PW_Active__c = true;
        } else {
            milestone.Id = milestoneIdOf(draft.milestoneId);
        }
        return milestone;
    }

    /**
     * The view of a milestone, with no reached date.
     * @param milestone the milestone
     * @return the view
     */
    public static PW_MilestoneViewDto viewOf(PW_Milestone__c milestone) {
        PW_MilestoneViewDto view = new PW_MilestoneViewDto();
        view.milestoneId = milestone.Id;
        view.name = milestone.Name;
        String type = milestone.PW_Milestone_Type__c;
        Decimal value = milestone.PW_Threshold__c;
        view.thresholdHours = type == TYPE_HOURS ? value : null;
        view.thresholdShifts = type == TYPE_SHIFTS || type == TYPE_FIRST_SHIFT ? value?.intValue() : null;
        view.thresholdYears = type == TYPE_YEARS ? value?.intValue() : null;
        return view;
    }

    private static Id milestoneIdOf(Id milestoneId) {
        if (milestoneId.getSObjectType() != PW_Milestone__c.SObjectType) {
            throw PW_Exception.validation(LABEL_VALIDATION, 'Not a milestone Id');
        }
        return milestoneId;
    }

    // The one threshold a draft sets decides the Type; none, or more than one, is refused.
    private static PW_Milestone__c thresholdOf(PW_MilestoneDraftDto draft) {
        List<PW_Milestone__c> given = new List<PW_Milestone__c>();
        addIfSet(given, TYPE_HOURS, draft.thresholdHours);
        addIfSet(given, TYPE_SHIFTS, draft.thresholdShifts);
        addIfSet(given, TYPE_YEARS, draft.thresholdYears);
        if (given.size() != 1) {
            throw new PW_Exception('Set exactly one threshold').withLabelKey(LABEL_NO_THRESHOLD);
        }
        Decimal value = given[0].PW_Threshold__c;
        if (value <= 0 || value >= MAX_THRESHOLD || Math.floor(value) != value) {
            throw PW_Exception.validation(LABEL_VALIDATION, 'A threshold is a whole number above zero');
        }
        return given[0];
    }

    private static void addIfSet(List<PW_Milestone__c> given, String type, Decimal value) {
        if (value != null) {
            given.add(new PW_Milestone__c(PW_Milestone_Type__c = type, PW_Threshold__c = value));
        }
    }
}
