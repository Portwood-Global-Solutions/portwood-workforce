/**
 * Staff reads of Intake Forms and their questions, in user mode. Every value goes in a bind.
 */
public inherited sharing class PW_IntakeFormsSelector {
    /** The most forms the Form Builder lists. */
    public static final Integer MAX_FORMS = 500;
    /** A form's fields and its questions in order, without the WHERE clause. */
    public static final String FORM_QUERY =
        'SELECT Id, Name, PW_Url_Slug__c, PW_Program__c, PW_Auto_Approve__c, PW_Active__c,' +
        ' (SELECT Id, PW_Question_Text__c, PW_Hint__c, PW_Answer_Type__c, PW_Required__c, PW_Order__c,' +
        ' PW_Options__c, PW_Maps_To_Field__c FROM PW_Questions__r ORDER BY PW_Order__c ASC, Id ASC)' +
        ' FROM PW_Intake_Form__c';

    /**
     * Every form the running user can see, with its questions in order.
     * @return the forms, by name
     */
    public List<PW_Intake_Form__c> selectAllWithQuestions() {
        return Database.queryWithBinds(
            FORM_QUERY + ' ORDER BY Name ASC, Id ASC LIMIT :maxForms',
            new Map<String, Object>{ 'maxForms' => MAX_FORMS },
            AccessLevel.USER_MODE
        );
    }

    /**
     * One form with its questions in order.
     * @param formId the form
     * @return the form, or null when the running user cannot see it or it does not exist
     */
    public PW_Intake_Form__c selectByIdWithQuestions(Id formId) {
        List<PW_Intake_Form__c> forms = Database.queryWithBinds(
            FORM_QUERY + ' WHERE Id = :formId LIMIT 1',
            new Map<String, Object>{ 'formId' => formId },
            AccessLevel.USER_MODE
        );
        return forms.isEmpty() ? null : forms[0];
    }
}
