/**
 * Checks a referee's answers against the reference form's questions and turns them into what the
 * Reference keeps: the answers as text (each question, then its answer), and the overall
 * recommendation.
 *
 * Answers are refused with PW_Error_Validation when the referee's name is missing, an answer names
 * a question that is not on this form (or names one twice), a choice is not one of the question's
 * options, or a required question has no answer. The recommendation is the answer to the question
 * that fills Would Recommend: one whose Maps To Field is PW_Recommends__c, or a Picklist question
 * whose options are exactly that field's values (Yes, With Reservations, No).
 */
public inherited sharing class PW_ScreeningReferenceAnswers {
    /** The most answers, and questions, on one reference form. */
    public static final Integer MAX_ANSWERS = 30;
    private static final Integer MAX_NAME = 120;
    private static final Integer MAX_TEXT = 32768;
    private static final String RECOMMENDS_FIELD = 'PW_Recommends__c';
    private static final Set<String> SINGLE_CHOICE = new Set<String>{ 'Picklist' };
    private static final String MULTI_CHOICE = 'Multi-Select';
    private static final Set<String> RECOMMEND_VALUES = recommendValues();

    /** The referee's name as they typed it, trimmed. */
    public String refereeName { get; private set; }
    /** Each answered question and its answer, in form order. */
    public String text { get; private set; }
    /** The overall recommendation, or null when the form does not ask for one. */
    public String recommends { get; private set; }

    /**
     * Checks the answers.
     * @param questions the form's questions, in order
     * @param response what the referee sent; not null
     * @throws PW_Exception.ValidationException when the answers do not fit the form
     */
    public PW_ScreeningReferenceAnswers(List<PW_Form_Question__c> questions, PW_ReferenceResponseDto response) {
        List<PW_AnswerInputDto> given = response.answers == null ? new List<PW_AnswerInputDto>() : response.answers;
        requireValid(String.isNotBlank(response.refereeName) && response.refereeName.trim().length() <= MAX_NAME);
        requireValid(given.size() <= MAX_ANSWERS);
        Map<Id, String> valueOf = valuesOf(new Map<Id, PW_Form_Question__c>(questions), given);
        List<String> blocks = new List<String>();
        for (PW_Form_Question__c question : questions) {
            String value = valueOf.get(question.Id);
            requireValid(String.isNotBlank(value) || question.PW_Required__c != true);
            if (String.isNotBlank(value)) {
                blocks.add(question.PW_Question_Text__c + '\n' + value);
                recommends = isRecommendation(question) && RECOMMEND_VALUES.contains(value) ? value : recommends;
            }
        }
        text = String.join(blocks, '\n\n');
        requireValid(text.length() <= MAX_TEXT);
        refereeName = response.refereeName.trim();
    }

    // Each answer by its question, which must be on this form and answered once.
    private static Map<Id, String> valuesOf(Map<Id, PW_Form_Question__c> questionOf, List<PW_AnswerInputDto> given) {
        Map<Id, String> valueOf = new Map<Id, String>();
        for (PW_AnswerInputDto answer : given) {
            requireValid(answer != null && questionOf.containsKey(answer.questionId));
            requireValid(
                !valueOf.containsKey(answer.questionId) && fits(questionOf.get(answer.questionId), answer.value)
            );
            valueOf.put(answer.questionId, answer.value?.trim());
        }
        return valueOf;
    }

    /**
     * One question as the public form shows it. Maps To Field stays out: it is setup, not something
     * a referee needs.
     * @param question the question
     * @return the view
     */
    public static PW_FormQuestionViewDto toView(PW_Form_Question__c question) {
        PW_FormQuestionViewDto view = new PW_FormQuestionViewDto();
        view.questionId = question.Id;
        view.label = question.PW_Question_Text__c;
        view.hintText = question.PW_Hint__c;
        view.questionType = question.PW_Answer_Type__c;
        view.required = question.PW_Required__c == true;
        view.sortOrder = question.PW_Order__c?.intValue();
        view.options = optionsOf(question);
        return view;
    }

    private static List<String> optionsOf(PW_Form_Question__c question) {
        List<String> options = new List<String>();
        for (String option : (question.PW_Options__c == null ? '' : question.PW_Options__c).split('\n')) {
            if (String.isNotBlank(option)) {
                options.add(option.trim());
            }
        }
        return options;
    }

    // A choice question takes only its options (a Multi-Select answer lists them with ";").
    private static Boolean fits(PW_Form_Question__c question, String value) {
        if (String.isBlank(value)) {
            return true;
        }
        Set<String> options = new Set<String>(optionsOf(question));
        List<String> chosen = new List<String>{ value.trim() };
        if (question.PW_Answer_Type__c == MULTI_CHOICE) {
            chosen = value.split(';');
        } else if (!SINGLE_CHOICE.contains(question.PW_Answer_Type__c)) {
            return value.length() <= MAX_TEXT;
        }
        for (String choice : chosen) {
            if (!options.contains(choice.trim())) {
                return false;
            }
        }
        return true;
    }

    private static Boolean isRecommendation(PW_Form_Question__c question) {
        return question.PW_Maps_To_Field__c == RECOMMENDS_FIELD ||
            (SINGLE_CHOICE.contains(question.PW_Answer_Type__c) &&
            new Set<String>(optionsOf(question)).equals(RECOMMEND_VALUES));
    }

    private static Set<String> recommendValues() {
        Set<String> values = new Set<String>();
        for (Schema.PicklistEntry entry : PW_Reference__c.PW_Recommends__c.getDescribe().getPicklistValues()) {
            values.add(entry.getValue());
        }
        return values;
    }

    private static void requireValid(Boolean valid) {
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The answers do not fit the reference form');
        }
    }
}
