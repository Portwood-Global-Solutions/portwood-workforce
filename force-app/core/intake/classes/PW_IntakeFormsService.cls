/**
 * The Forms part of the Intake service: the Form Builder saves, publishes, and lists forms in user
 * mode, and the public Apply page reads one active form by its web address through
 * PW_IntakeFormsSystem.
 *
 * A form's questions are saved as a whole: questions left out of a draft are removed. A question may
 * fill only the Contact fields in the contract's ContactField list.
 */
public with sharing class PW_IntakeFormsService implements PW_IIntakeFormsService {
    private static final String FORM_CLOSED = 'PW_Error_Int_Form_Closed';
    private static final String SLUG_TAKEN = 'PW_Error_Int_Slug_Taken';
    private static final String BAD_FIELD_MAP = 'PW_Error_Int_Bad_Field_Map';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String DEFAULT_PURPOSE = 'Volunteer Application';
    private static final Pattern SLUG = Pattern.compile('^[a-z0-9]+(-[a-z0-9]+)*$');
    private static final Integer MAX_NAME = 80;
    private static final Integer MAX_SLUG = 60;
    private static final Integer MAX_TEXT = 255;
    private static final Set<String> CHOICE_TYPES = new Set<String>{ 'Picklist', 'Multi-Select' };
    /** The Contact fields a question may fill (the contract's ContactField list). */
    private static final Set<String> CONTACT_FIELDS = new Set<String>{
        'Email',
        'Phone',
        'MobilePhone',
        'Birthdate',
        'MailingStreet',
        'MailingCity',
        'MailingState',
        'MailingPostalCode',
        'MailingCountry',
        'PW_Emergency_Contact_Name__c',
        'PW_Emergency_Contact_Phone__c',
        'PW_Emergency_Contact_Relation__c',
        'PW_Preferred_Language__c',
        'PW_Email_Opt_In__c',
        'PW_Age_Range__c',
        'PW_Gender__c',
        'PW_Race_Ethnicity__c',
        'PW_Veteran_Status__c',
        'PW_Disability_Status__c'
    };

    /**
     * An active form by its web address, for the public Apply page. A closed form and an unknown
     * address get the same answer.
     * @param slug the web address
     * @return the form
     */
    public PW_IntakeFormViewDto getPublicForm(String slug) {
        PW_Intake_Form__c form = String.isBlank(slug) ? null : PW_IntakeFormsSystem.formBySlug(slug);
        if (form?.PW_Active__c != true) {
            throw PW_Exception.validation(FORM_CLOSED, 'No active form at that address');
        }
        return toView(form);
    }

    /**
     * Every form the user can see, for the Form Builder.
     * @return the forms, by name, each with its questions in order
     */
    public List<PW_IntakeFormViewDto> listForms() {
        if (!Schema.SObjectType.PW_Intake_Form__c.isAccessible()) {
            throw PW_Exception.notAuthorized('The user cannot read Intake Forms');
        }
        List<PW_IntakeFormViewDto> views = new List<PW_IntakeFormViewDto>();
        for (PW_Intake_Form__c form : new PW_IntakeFormsSelector().selectAllWithQuestions()) {
            views.add(toView(form));
        }
        return views;
    }

    /**
     * Saves a form and its questions. A new form starts closed; publishForm opens it.
     * @param draft the form
     * @return the saved form
     */
    public PW_IntakeFormViewDto saveFormDraft(PW_IntakeFormDraftDto draft) {
        checkDraft(draft);
        PW_IntakeFormsSelector selector = new PW_IntakeFormsSelector();
        PW_Intake_Form__c form = new PW_Intake_Form__c(Id = draft.formId);
        Map<Id, PW_Form_Question__c> removed = new Map<Id, PW_Form_Question__c>();
        if (draft.formId == null) {
            form.PW_Purpose__c = DEFAULT_PURPOSE;
            form.PW_Active__c = false;
        } else {
            removed.putAll(findForm(selector, draft.formId).PW_Questions__r);
        }
        if (PW_IntakeFormsSystem.countOtherFormsWithSlug(draft.slug, draft.formId) > 0) {
            throw PW_Exception.validation(SLUG_TAKEN, 'Another form uses ' + draft.slug);
        }
        form.Name = draft.name.trim();
        form.PW_Url_Slug__c = draft.slug;
        form.PW_Program__c = draft.programId;
        form.PW_Auto_Approve__c = draft.autoApprove == true;
        Database.upsert(form, AccessLevel.USER_MODE);
        List<PW_Form_Question__c> questions = new List<PW_Form_Question__c>();
        for (PW_FormQuestionViewDto question : draft.questions) {
            questions.add(toRecord(question, form.Id, removed));
        }
        Database.delete(removed.values(), AccessLevel.USER_MODE);
        Database.upsert(questions, AccessLevel.USER_MODE);
        return toView(selector.selectByIdWithQuestions(form.Id));
    }

    /**
     * Opens a form at its web address.
     * @param formId the form
     * @return the form, now active
     */
    public PW_IntakeFormViewDto publishForm(Id formId) {
        PW_Intake_Form__c form = findForm(new PW_IntakeFormsSelector(), formId);
        if (form.PW_Questions__r.isEmpty()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A form needs at least one question');
        }
        Database.update(new PW_Intake_Form__c(Id = form.Id, PW_Active__c = true), AccessLevel.USER_MODE);
        PW_IntakeFormViewDto view = toView(form);
        view.active = true;
        return view;
    }

    private static PW_Intake_Form__c findForm(PW_IntakeFormsSelector selector, Id formId) {
        PW_Intake_Form__c form = selector.selectByIdWithQuestions(formId);
        if (form == null) {
            throw new PW_Exception('No form ' + formId).withLabelKey(NOT_FOUND);
        }
        return form;
    }

    private static void checkDraft(PW_IntakeFormDraftDto draft) {
        Boolean complete = draft != null && fits(draft.name, MAX_NAME) && fits(draft.slug, MAX_SLUG);
        refuseUnless(
            complete && SLUG.matcher(draft.slug).matches(),
            PW_Exception.LABEL_VALIDATION,
            'A form needs a name and a web address of small letters, numbers, and dashes'
        );
        draft.questions = draft.questions == null ? new List<PW_FormQuestionViewDto>() : draft.questions;
        Set<String> types = answerTypes();
        for (PW_FormQuestionViewDto question : draft.questions) {
            checkQuestion(question, types);
        }
    }

    private static void checkQuestion(PW_FormQuestionViewDto question, Set<String> types) {
        Boolean labelled = question != null && fits(question.label, MAX_TEXT);
        Boolean typed =
            labelled &&
            types.contains(question.questionType) &&
            (question.hintText == null ||
            question.hintText.length() <= MAX_TEXT);
        Boolean hasChoices =
            typed &&
            (!CHOICE_TYPES.contains(question.questionType) ||
            !(question.options == null || question.options.isEmpty()));
        refuseUnless(
            hasChoices,
            PW_Exception.LABEL_VALIDATION,
            'A question needs a label, a known type, and choices for a list'
        );
        Boolean fillable = question.mapsToField == null || CONTACT_FIELDS.contains(question.mapsToField);
        refuseUnless(fillable, BAD_FIELD_MAP, 'A question cannot fill ' + question.mapsToField);
    }

    private static Boolean fits(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.length() <= maxLength;
    }

    private static void refuseUnless(Boolean valid, String labelKey, String detail) {
        if (!valid) {
            throw PW_Exception.validation(labelKey, detail);
        }
    }

    private static Set<String> answerTypes() {
        Set<String> types = new Set<String>();
        for (Schema.PicklistEntry entry : PW_Form_Question__c.PW_Answer_Type__c.getDescribe().getPicklistValues()) {
            types.add(entry.getValue());
        }
        return types;
    }

    private static PW_Form_Question__c toRecord(
        PW_FormQuestionViewDto question,
        Id formId,
        Map<Id, PW_Form_Question__c> removed
    ) {
        PW_Form_Question__c record = new PW_Form_Question__c(
            PW_Question_Text__c = question.label.trim(),
            PW_Hint__c = question.hintText,
            PW_Answer_Type__c = question.questionType,
            PW_Required__c = question.required == true,
            PW_Order__c = question.sortOrder,
            PW_Options__c = question.options == null ? null : String.join(question.options, '\n'),
            PW_Maps_To_Field__c = question.mapsToField
        );
        Boolean onThisForm = question.questionId == null || removed.remove(question.questionId) != null;
        refuseUnless(onThisForm, PW_Exception.LABEL_VALIDATION, 'The question is not on this form');
        record.Id = question.questionId;
        if (record.Id == null) {
            record.PW_Intake_Form__c = formId;
        }
        return record;
    }

    private static PW_IntakeFormViewDto toView(PW_Intake_Form__c form) {
        PW_IntakeFormViewDto view = new PW_IntakeFormViewDto();
        view.formId = form.Id;
        view.name = form.Name;
        view.slug = form.PW_Url_Slug__c;
        view.programId = form.PW_Program__c;
        view.autoApprove = form.PW_Auto_Approve__c;
        view.active = form.PW_Active__c;
        view.questions = new List<PW_FormQuestionViewDto>();
        for (PW_Form_Question__c record : form.PW_Questions__r) {
            PW_FormQuestionViewDto question = new PW_FormQuestionViewDto();
            question.questionId = record.Id;
            question.label = record.PW_Question_Text__c;
            question.hintText = record.PW_Hint__c;
            question.questionType = record.PW_Answer_Type__c;
            question.required = record.PW_Required__c;
            question.sortOrder = record.PW_Order__c?.intValue();
            question.options = String.isBlank(record.PW_Options__c)
                ? new List<String>()
                : record.PW_Options__c.split('\n');
            question.mapsToField = record.PW_Maps_To_Field__c;
            view.questions.add(question);
        }
        return view;
    }
}
