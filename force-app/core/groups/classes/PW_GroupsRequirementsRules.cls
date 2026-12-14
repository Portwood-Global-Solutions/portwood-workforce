/**
 * Input rules for the Requirements part of the Groups service: what a valid requirement draft is,
 * which Ids may be trusted, and how a draft lands on a Service Requirement record.
 */
public inherited sharing class PW_GroupsRequirementsRules {
    private static final Set<String> KINDS = new Set<String>{
        'Court Ordered',
        'School',
        'Scholarship',
        'Employer',
        'Other'
    };
    private static final Integer MAX_SUPERVISOR_NAME = 120;
    private static final Integer MAX_EMAIL = 80;
    private static final String EMAIL_FORMAT = '[^@\\s]+@[^@\\s]+\\.[^@\\s]+';
    private static final String VERSION_ID_FORMAT = '068[a-zA-Z0-9]{12}([a-zA-Z0-9]{3})?';

    /**
     * Refuses a draft that is missing an answer or has one that is not valid.
     * @param draft the requirement draft
     */
    public static void checkDraft(PW_ServiceRequirementDraftDto draft) {
        Boolean filled =
            draft != null &&
            isIdOf(draft.contactId, Contact.SObjectType) &&
            KINDS.contains(draft.kind) &&
            draft.targetHours > 0 &&
            draft.dueDate != null;
        if (!filled || !isBlankOrIdOf(draft.requirementId) || !supervisorFits(draft)) {
            throw invalid('The requirement is incomplete or not valid');
        }
    }

    /**
     * Puts a checked draft's answers on a record.
     * @param record the record to fill
     * @param draft the checked draft
     * @return the record
     */
    public static PW_Service_Requirement__c applyDraft(
        PW_Service_Requirement__c record,
        PW_ServiceRequirementDraftDto draft
    ) {
        record.PW_Requirement_Type__c = draft.kind;
        record.PW_Target_Hours__c = draft.targetHours;
        record.PW_Due_Date__c = draft.dueDate;
        record.PW_Supervisor_Name__c = String.isBlank(draft.supervisorName) ? null : draft.supervisorName.trim();
        record.PW_Supervisor_Email__c = String.isBlank(draft.supervisorEmail) ? null : draft.supervisorEmail.trim();
        return record;
    }

    /**
     * Says whether an Id is one of the expected object.
     * @param value the Id, perhaps from the browser
     * @param expected the object it must be
     * @return true when it is
     */
    public static Boolean isIdOf(Id value, Schema.SObjectType expected) {
        return value != null && value.getSObjectType() == expected;
    }

    /**
     * The requirement's letter file, when Letter File ID holds a ContentVersion Id.
     * @param record the requirement
     * @return the ContentVersion Id, or null
     */
    public static Id letterIdOf(PW_Service_Requirement__c record) {
        String value = record.PW_Letter_File_Id__c;
        return value != null && Pattern.matches(VERSION_ID_FORMAT, value) ? (Id) value : null;
    }

    /**
     * The letter files of some requirements.
     * @param records the requirements
     * @return their ContentVersion Ids
     */
    public static Set<Id> letterIdsOf(List<PW_Service_Requirement__c> records) {
        Set<Id> ids = new Set<Id>();
        for (PW_Service_Requirement__c record : records) {
            if (letterIdOf(record) != null) {
                ids.add(letterIdOf(record));
            }
        }
        return ids;
    }

    /**
     * A labeled validation error.
     * @param detail what was wrong, for the log
     * @return the error to throw
     */
    public static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    private static Boolean isBlankOrIdOf(Id requirementId) {
        return requirementId == null || isIdOf(requirementId, PW_Service_Requirement__c.SObjectType);
    }

    private static Boolean supervisorFits(PW_ServiceRequirementDraftDto draft) {
        Boolean nameFits =
            String.isBlank(draft.supervisorName) || draft.supervisorName.trim().length() <= MAX_SUPERVISOR_NAME;
        String email = draft.supervisorEmail;
        return nameFits &&
            (String.isBlank(email) ||
            (email.trim().length() <= MAX_EMAIL && Pattern.matches(EMAIL_FORMAT, email.trim())));
    }
}
