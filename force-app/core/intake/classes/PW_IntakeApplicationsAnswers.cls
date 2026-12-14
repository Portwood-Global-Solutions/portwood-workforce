/**
 * The rules for one answer: whether it fits its question's type, and how a mapped answer fills a
 * new Contact's field.
 *
 * A Picklist answer is one of the question's choices; a Multi-Select answer is some of them joined
 * by ; with no spaces (A22). Dates are yyyy-mm-dd, Checkbox is true or false, Number is a number,
 * and Email is an email address. Only a File answer carries a file, and only a PDF, PNG, JPEG, GIF,
 * or HEIC judged by its first bytes (A41, RT-31 and RT-32); a File question is answered by its
 * file, any other question by its text. A mapped answer fills a Contact
 * field only when the field is in PW_IntakeContactFields (checked right before every put, because
 * Maps To Contact Field is free text staff can edit) and the value suits the field. Any other
 * mapping is skipped and logged; the answer is still saved.
 */
public inherited sharing class PW_IntakeApplicationsAnswers {
    private static final String MULTI_SELECT = 'Multi-Select';
    private static final String FILE = 'File';
    private static final String LOG_SOURCE = 'PW_IntakeApplicationsAnswers';

    private final Boolean onlyWhatTheUserMayCreate;

    /**
     * Builds the rules for one way of saving.
     * @param mode USER_MODE fills only Contact fields the running user may create; SYSTEM_MODE
     *     fills any field on the list
     */
    public PW_IntakeApplicationsAnswers(AccessLevel mode) {
        this.onlyWhatTheUserMayCreate = mode == AccessLevel.USER_MODE;
    }

    /**
     * True when an answer carries neither text nor a file.
     * @param answer the answer
     * @return whether it is empty
     */
    public static Boolean isBlank(PW_AnswerInputDto answer) {
        return String.isBlank(answer.value) && answer.file == null;
    }

    /**
     * True when an answer counts as answering its question: a file for a File question, text for
     * any other.
     * @param question the question
     * @param answer the answer
     * @return whether a required question is answered
     */
    public static Boolean answers(PW_Form_Question__c question, PW_AnswerInputDto answer) {
        return question.PW_Answer_Type__c == FILE ? answer.file != null : String.isNotBlank(answer.value);
    }

    /**
     * True when an answer suits its question.
     * @param question the question
     * @param answer the answer
     * @return whether to accept it
     */
    public static Boolean fits(PW_Form_Question__c question, PW_AnswerInputDto answer) {
        if (answer.file != null && question.PW_Answer_Type__c != FILE) {
            return false;
        }
        if (
            !PW_IntakeApplicationsSubmission.textFits(answer.value) ||
            !PW_IntakeApplicationsSubmission.fileFits(answer.file)
        ) {
            return false;
        }
        return String.isBlank(answer.value) || valueFits(question, answer.value);
    }

    /**
     * Copies a mapped answer onto a new Contact when the field and value allow it.
     * @param created the new Contact
     * @param question the question
     * @param answer the answer
     */
    public void fill(Contact created, PW_Form_Question__c question, PW_AnswerInputDto answer) {
        String fieldName = question?.PW_Maps_To_Field__c;
        if (String.isBlank(answer.value) || String.isBlank(fieldName)) {
            return;
        }
        if (!PW_IntakeContactFields.allows(fieldName)) {
            PW_ErrorLog.log(
                LOG_SOURCE,
                'Question ' +
                    question.Id +
                    ' maps to a field answers may not fill; the answer was saved but not copied',
                PW_ErrorLog.SEVERITY_WARNING
            );
            return;
        }
        Schema.DescribeFieldResult field = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap()
            .get(fieldName)
            .getDescribe();
        if (onlyWhatTheUserMayCreate && !field.isCreateable()) {
            return;
        }
        Object value = convert(field, answer.value.trim());
        if (value != null) {
            created.put(fieldName, value);
        }
    }

    private static Boolean valueFits(PW_Form_Question__c question, String value) {
        switch on question.PW_Answer_Type__c {
            when 'Picklist', 'Multi-Select' {
                return choicesFit(question, value);
            }
            when 'Date' {
                return asDate(value) != null;
            }
            when 'Number' {
                return asNumber(value) != null;
            }
            when 'Checkbox' {
                return value == 'true' || value == 'false';
            }
            when 'Email' {
                return PW_IntakeApplicationsSubmission.isEmail(value);
            }
            when else {
                return true;
            }
        }
    }

    private static Boolean choicesFit(PW_Form_Question__c question, String value) {
        Set<String> options = new Set<String>(
            String.isBlank(question.PW_Options__c) ? new List<String>() : question.PW_Options__c.split('\n')
        );
        List<String> picked = question.PW_Answer_Type__c == MULTI_SELECT ? value.split(';') : new List<String>{ value };
        return options.containsAll(picked) && new Set<String>(picked).size() == picked.size();
    }

    private static Object convert(Schema.DescribeFieldResult field, String value) {
        switch on field.getType() {
            when DATE {
                return asDate(value);
            }
            when BOOLEAN {
                return value == 'true';
            }
            when PICKLIST, MULTIPICKLIST {
                return isActiveValue(field, value) ? value : null;
            }
            when else {
                return value.left(field.getLength());
            }
        }
    }

    private static Boolean isActiveValue(Schema.DescribeFieldResult field, String value) {
        for (Schema.PicklistEntry entry : field.getPicklistValues()) {
            if (entry.isActive() && entry.getValue() == value) {
                return true;
            }
        }
        return false;
    }

    private static Date asDate(String value) {
        try {
            return Pattern.matches('\\d{4}-\\d{2}-\\d{2}', value) ? Date.valueOf(value) : null;
        } catch (TypeException error) {
            return null;
        }
    }

    private static Decimal asNumber(String value) {
        try {
            return Decimal.valueOf(value);
        } catch (TypeException error) {
            return null;
        }
    }
}
