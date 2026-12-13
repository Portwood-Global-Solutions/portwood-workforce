/**
 * Flow action: may this person take this shift, and if not, why, in plain words. A thin wrapper over
 * `Eligibility.checkEligibility`; all the rules live in `PW_EligibilityChecksService`.
 *
 * All the requests of one Flow interview batch are checked in one call. A refused call (too many
 * people or shifts, an unknown shift, a broken custom check) does not stop the Flow: every request
 * gets eligible false, the error's label key, and its message, so the Flow can show it on the step.
 */
public with sharing class PW_CheckEligibilityAction {
    private static final String REASON_LABEL_PREFIX = 'PW_Elg_Reason_';

    /**
     * Checks each person against each shift.
     * @param requests one person and one shift each
     * @return one answer per request, in order
     */
    @InvocableMethod(
        label='Check Eligibility'
        description='Says whether a person may take a shift, and why not in plain words.'
        category='Portwood Workforce'
    )
    public static List<Result> check(List<Request> requests) {
        List<Id> contactIds = new List<Id>();
        List<Id> shiftIds = new List<Id>();
        for (Request request : requests) {
            contactIds.add(request.contactId);
            shiftIds.add(request.shiftId);
        }
        List<Result> answers = new List<Result>();
        try {
            Map<String, PW_EligibilityResultDto> byPair = new Map<String, PW_EligibilityResultDto>();
            for (
                PW_EligibilityResultDto result : PW_EligibilityServices.checks().checkEligibility(contactIds, shiftIds)
            ) {
                byPair.put(result.contactId + '|' + result.shiftId, result);
            }
            for (Request request : requests) {
                answers.add(answerFor(byPair.get(request.contactId + '|' + request.shiftId)));
            }
        } catch (PW_Exception error) {
            Result answer = refused(error);
            for (Integer index = 0; index < requests.size(); index++) {
                answers.add(answer);
            }
        }
        return answers;
    }

    private static Result answerFor(PW_EligibilityResultDto result) {
        Result answer = new Result();
        List<String> lines = new List<String>();
        for (PW_EligibilityReasonDto reason : result.reasons) {
            answer.reasonCodes.add(reason.code);
            lines.add(wordsFor(reason.code));
        }
        answer.eligible = result.eligible;
        answer.message = String.join(lines, '\n');
        return answer;
    }

    private static Result refused(PW_Exception error) {
        Result answer = new Result();
        answer.errorKey = error.getLabelKey();
        answer.message = error.getUserMessage();
        return answer;
    }

    /**
     * The plain words for a reason code, in the running user's language.
     * @param code an EligibilityReasonCode
     * @return the words, or the code when it has no label (an organization's own reason)
     */
    @TestVisible
    private static String wordsFor(String code) {
        String labelName = REASON_LABEL_PREFIX + String.join(code.splitByCharacterTypeCamelCase(), '_');
        return PW_Exception.labelOrNull(labelName) ?? code;
    }

    /**
     * One person and one shift to check.
     */
    public inherited sharing class Request {
        /** The person. */
        @InvocableVariable(label='Person (Contact Id)' required=true)
        public Id contactId;

        /** The shift. */
        @InvocableVariable(label='Shift Id' required=true)
        public Id shiftId;
    }

    /**
     * The answer for one person and shift.
     */
    public inherited sharing class Result {
        /** Whether nothing blocks the person from the shift. */
        @InvocableVariable(label='Eligible')
        public Boolean eligible = false;

        /** The reason codes, blocking or not, in the order the checks found them. */
        @InvocableVariable(label='Reason Codes')
        public List<String> reasonCodes = new List<String>();

        /** Every reason in plain words, one per line. */
        @InvocableVariable(label='Reasons in Plain Words')
        public String message = '';

        /** The error's label key when the check could not run. */
        @InvocableVariable(label='Error Label Key')
        public String errorKey;
    }
}
