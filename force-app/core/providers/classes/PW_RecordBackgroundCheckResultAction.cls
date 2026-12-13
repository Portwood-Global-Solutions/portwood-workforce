/**
 * The Flow action a background check adapter answers with. It is the only way results come in:
 * Portwood has no web endpoint and no shared secret for provider results. Only a user holding the
 * `PW_Provider_Intake` custom permission may run it; anyone else gets every result back refused.
 * Each result must bring back the Correlation ID from the Provider Request event. Takes any number
 * of results and passes them to `ProviderSlots.recordBackgroundCheckResults` 200 at a time.
 */
public with sharing class PW_RecordBackgroundCheckResultAction {
    /**
     * Stores background check results.
     * @param requests one result per Flow interview
     * @return one outcome per result, in order
     */
    @InvocableMethod(
        label='Record Background Check Result'
        description='Stores a background check result from a provider: status, dates, and the provider reference only.'
        category='Portwood'
    )
    public static List<Result> record(List<Request> requests) {
        List<Result> outcomes = new List<Result>();
        if (!FeatureManagement.checkPermission(PW_ProviderSlotsChecksService.INTAKE_PERMISSION)) {
            for (Request request : requests) {
                outcomes.add(outcome(request.checkId, false, PW_Exception.LABEL_NOT_AUTHORIZED));
            }
            return outcomes;
        }
        List<PW_BackgroundCheckResultDto> chunk = new List<PW_BackgroundCheckResultDto>();
        for (Request request : requests) {
            chunk.add(request.toDto());
            if (chunk.size() == PW_ProviderSlotsChecksService.MAX_ITEMS) {
                outcomes.addAll(recordChunk(chunk));
                chunk = new List<PW_BackgroundCheckResultDto>();
            }
        }
        if (!chunk.isEmpty()) {
            outcomes.addAll(recordChunk(chunk));
        }
        return outcomes;
    }

    private static List<Result> recordChunk(List<PW_BackgroundCheckResultDto> chunk) {
        List<Result> outcomes = new List<Result>();
        try {
            for (PW_RecordResultDto row : PW_ProviderSlotsServices.checks().recordBackgroundCheckResults(chunk)) {
                Boolean stored = row.success == true;
                outcomes.add(outcome(row.recordId, stored, row.errorKey));
            }
        } catch (PW_Exception error) {
            for (PW_BackgroundCheckResultDto item : chunk) {
                outcomes.add(outcome(item.checkId, false, error.getLabelKey()));
            }
        }
        return outcomes;
    }

    private static Result outcome(Id recordId, Boolean success, String errorKey) {
        Result row = new Result();
        row.recordId = recordId;
        row.success = success;
        row.errorKey = errorKey;
        return row;
    }

    /** One result from the provider. */
    public class Request {
        @InvocableVariable(
            label='Request ID'
            description='The Correlation ID from the Provider Request event.'
            required=true
        )
        public String requestKey;

        @InvocableVariable(label='Background Check ID' description='The Background Check the result is for.')
        public Id checkId;

        @InvocableVariable(
            label='Status'
            description='In Progress, Clear, Needs Review, Not Eligible, Cancelled, or Expired.'
            required=true
        )
        public String status;

        @InvocableVariable(label='Completed On' description='The day the check finished.')
        public Date completedOn;

        @InvocableVariable(label='Expires On' description='The day the check must be run again.')
        public Date expiresOn;

        @InvocableVariable(label='Provider Reference' description='The provider ID for this check.')
        public String providerReference;

        private PW_BackgroundCheckResultDto toDto() {
            PW_BackgroundCheckResultDto dto = new PW_BackgroundCheckResultDto();
            dto.requestKey = requestKey;
            dto.checkId = checkId;
            dto.status = status;
            dto.completedOn = completedOn;
            dto.expiresOn = expiresOn;
            dto.providerReference = providerReference;
            return dto;
        }
    }

    /** What happened to one result. */
    public class Result {
        @InvocableVariable(label='Background Check ID' description='The check the result was stored on.')
        public Id recordId;

        @InvocableVariable(label='Stored' description='True when the result was stored.')
        public Boolean success;

        @InvocableVariable(label='Error Key' description='The label key that says why the result was refused.')
        public String errorKey;
    }
}
