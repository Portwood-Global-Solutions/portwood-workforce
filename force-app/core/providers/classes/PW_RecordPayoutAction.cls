/**
 * The Flow action the org's payment tool answers a payout request with. It is the only way payout
 * results come in: Portwood has no web endpoint for them and never stores bank or tax details.
 * Only a user holding the `PW_Provider_Intake` custom permission may run it; anyone else gets every
 * result back refused. Each result must bring back the Correlation ID from the Provider Request
 * event. Takes any number of results and passes them to `ProviderSlots.recordPayoutResults` 200 at
 * a time.
 */
public with sharing class PW_RecordPayoutAction {
    /**
     * Stores payout results.
     * @param requests one result per Flow interview
     * @return one outcome per result, in order
     */
    @InvocableMethod(
        label='Record Payout'
        description='Stores a payout result from the payment tool: status and the provider reference.'
        category='Portwood'
    )
    public static List<Result> record(List<Request> requests) {
        List<List<PW_PayoutResultDto>> groups = new List<List<PW_PayoutResultDto>>();
        for (Integer i = 0; i < requests.size(); i++) {
            if (Math.mod(i, PW_ProviderSlotsStipendsService.MAX_ITEMS) == 0) {
                groups.add(new List<PW_PayoutResultDto>());
            }
            groups[groups.size() - 1].add(requests[i].toDto());
        }
        Boolean allowed = FeatureManagement.checkPermission(PW_ProviderSlotsStipendsService.INTAKE_PERMISSION);
        List<Result> answers = new List<Result>();
        for (List<PW_PayoutResultDto> grouped : groups) {
            answers.addAll(answer(grouped, allowed));
        }
        return answers;
    }

    private static List<Result> answer(List<PW_PayoutResultDto> grouped, Boolean allowed) {
        List<Result> answers = new List<Result>();
        if (!allowed) {
            for (PW_PayoutResultDto item : grouped) {
                answers.add(answerFor(item.payoutId, PW_Exception.LABEL_NOT_AUTHORIZED));
            }
            return answers;
        }
        try {
            for (PW_RecordResultDto stored : PW_ProviderSlotsServices.stipends().recordPayoutResults(grouped)) {
                answers.add(answerFor(stored.recordId, stored.errorKey));
            }
        } catch (PW_Exception refusal) {
            for (PW_PayoutResultDto item : grouped) {
                answers.add(answerFor(item.payoutId, refusal.getLabelKey()));
            }
        }
        return answers;
    }

    private static Result answerFor(Id recordId, String errorKey) {
        Result answer = new Result();
        answer.recordId = recordId;
        answer.success = errorKey == null;
        answer.errorKey = errorKey;
        return answer;
    }

    /** One payout result. */
    public class Request {
        @InvocableVariable(
            label='Request ID'
            description='The Correlation ID from the Provider Request event.'
            required=true
        )
        public String requestKey;

        @InvocableVariable(label='Payout ID' description='The Payout the result is for.')
        public Id payoutId;

        @InvocableVariable(label='Status' description='Pending, Sent, Paid, or Failed.' required=true)
        public String status;

        @InvocableVariable(label='Provider Reference' description='The provider ID for this payout.')
        public String providerReference;

        private PW_PayoutResultDto toDto() {
            PW_PayoutResultDto dto = new PW_PayoutResultDto();
            dto.requestKey = requestKey;
            dto.payoutId = payoutId;
            dto.status = status;
            dto.providerReference = providerReference;
            return dto;
        }
    }

    /** What happened to one payout result. */
    public class Result {
        @InvocableVariable(label='Payout ID' description='The Payout the result was stored on.')
        public Id recordId;

        @InvocableVariable(label='Stored' description='True when the result was stored.')
        public Boolean success;

        @InvocableVariable(label='Error Key' description='The label key that says why the result was refused.')
        public String errorKey;
    }
}
