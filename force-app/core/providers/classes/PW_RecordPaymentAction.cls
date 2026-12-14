/**
 * The Flow action the org's payment app or Flow answers a checkout with. It is the only way
 * payment results come in: Portwood has no web endpoint for them and never sees a card number.
 * Only a user holding the `PW_Provider_Intake` custom permission may run it; anyone else gets
 * every result back refused. Each result must bring back the Correlation ID from the Provider
 * Request event. Takes any number of results and passes them to
 * `ProviderSlots.recordPaymentResults` 200 at a time.
 */
public with sharing class PW_RecordPaymentAction {
    /**
     * Stores payment results.
     * @param requests one result per Flow interview
     * @return one outcome per result, in order
     */
    @InvocableMethod(
        label='Record Payment'
        description='Stores a payment result for a paid registration: status, amount, and the provider reference.'
        category='Portwood'
    )
    public static List<Result> record(List<Request> requests) {
        List<Result> outcomes = new List<Result>();
        Boolean allowed = FeatureManagement.checkPermission(PW_ProviderSlotsPaymentsService.INTAKE_PERMISSION);
        Integer size = PW_ProviderSlotsPaymentsService.MAX_ITEMS;
        for (Integer start = 0; start < requests.size(); start += size) {
            List<PW_PaymentResultDto> batch = new List<PW_PaymentResultDto>();
            for (Integer i = start; i < Math.min(start + size, requests.size()); i++) {
                batch.add(requests[i].toDto());
            }
            outcomes.addAll(recordBatch(batch, allowed));
        }
        return outcomes;
    }

    private static List<Result> recordBatch(List<PW_PaymentResultDto> batch, Boolean allowed) {
        List<Result> outcomes = new List<Result>();
        List<PW_RecordResultDto> rows = refusals(batch.size(), PW_Exception.LABEL_NOT_AUTHORIZED);
        try {
            if (allowed) {
                rows = PW_ProviderSlotsServices.payments().recordPaymentResults(batch);
            }
        } catch (PW_Exception error) {
            rows = refusals(batch.size(), error.getLabelKey());
        }
        for (PW_RecordResultDto row : rows) {
            Result outcome = new Result();
            outcome.recordId = row.recordId;
            outcome.success = row.success == true;
            outcome.errorKey = row.errorKey;
            outcomes.add(outcome);
        }
        return outcomes;
    }

    private static List<PW_RecordResultDto> refusals(Integer count, String labelKey) {
        List<PW_RecordResultDto> rows = new List<PW_RecordResultDto>();
        for (Integer i = 0; i < count; i++) {
            PW_RecordResultDto refused = new PW_RecordResultDto();
            refused.success = false;
            refused.errorKey = labelKey;
            rows.add(refused);
        }
        return rows;
    }

    /** One payment result. */
    public class Request {
        @InvocableVariable(
            label='Request ID'
            description='The Correlation ID from the Provider Request event.'
            required=true
        )
        public String requestKey;

        @InvocableVariable(label='Registration ID' description='The registration the payment is for.')
        public Id registrationId;

        @InvocableVariable(label='Status' description='Pending, Paid, Refunded, Failed, or Cancelled.' required=true)
        public String status;

        @InvocableVariable(label='Amount' description='The amount paid or refunded.')
        public Decimal amount;

        @InvocableVariable(label='Provider Reference' description='The provider ID for this payment.')
        public String providerReference;

        private PW_PaymentResultDto toDto() {
            PW_PaymentResultDto dto = new PW_PaymentResultDto();
            dto.requestKey = requestKey;
            dto.registrationId = registrationId;
            dto.status = status;
            dto.amount = amount;
            dto.providerReference = providerReference;
            return dto;
        }
    }

    /** What happened to one payment result. */
    public class Result {
        @InvocableVariable(label='Payment ID' description='The Payment the result was stored on.')
        public Id recordId;

        @InvocableVariable(label='Stored' description='True when the result was stored.')
        public Boolean success;

        @InvocableVariable(label='Error Key' description='The label key that says why the result was refused.')
        public String errorKey;
    }
}
