/**
 * Flow action for Waiver.recordExternalAcceptances: records waivers signed outside the portal
 * (DocGen, paper). A thin wrapper; the rules live in PW_WaiverSigningService. Each Flow interview
 * passes one signature, and every interview in a transaction is saved in one call.
 *
 * The action and field labels below are plain literals: Apex annotation values must be literals,
 * so they cannot come from score labels.
 */
public with sharing class PW_RecordSignatureAction {
    /**
     * Records one outside signature per request.
     * @param requests one request per Flow interview
     * @return one result per request, in order
     */
    @InvocableMethod(
        label='Record a Waiver Signed Elsewhere'
        description='Saves a waiver signature made on paper or through DocGen. A bad row fails alone.'
        category='Portwood'
    )
    public static List<Result> record(List<Request> requests) {
        List<PW_ExternalAcceptanceDto> rows = new List<PW_ExternalAcceptanceDto>();
        for (Request request : requests) {
            PW_ExternalAcceptanceDto row = new PW_ExternalAcceptanceDto();
            row.contactId = request.contactId;
            row.templateId = request.templateId;
            row.signedOn = request.signedOn;
            row.signedPdfId = request.signedPdfId;
            row.channel = request.channel;
            row.provider = String.isBlank(request.provider) ? 'Native' : request.provider;
            row.providerReference = request.providerReference;
            rows.add(row);
        }
        List<Result> results = new List<Result>();
        for (PW_RecordResultDto answer : PW_WaiverServices.signing().recordExternalAcceptances(rows)) {
            Result result = new Result();
            result.signatureId = answer.recordId;
            result.success = answer.success;
            result.errorKey = answer.errorKey;
            results.add(result);
        }
        return results;
    }

    /**
     * What the Flow passes in.
     */
    public inherited sharing class Request {
        @InvocableVariable(label='Person ID' description='The person the waiver covers.' required=true)
        public Id contactId;
        @InvocableVariable(label='Waiver Template ID' description='The Active waiver version signed.' required=true)
        public Id templateId;
        @InvocableVariable(label='Signed On' description='When the waiver was signed.' required=true)
        public Datetime signedOn;
        @InvocableVariable(label='PDF File ID' description='ContentVersion ID of the signed copy, if any.')
        public Id signedPdfId;
        @InvocableVariable(label='Channel' description='Portal, Kiosk, Console, or Paper.' required=true)
        public String channel;
        @InvocableVariable(label='Provider' description='Native or DocGen. Native if blank.')
        public String provider;
        @InvocableVariable(label='Provider Reference' description='The request ID from DocGen, if any.')
        public String providerReference;
    }

    /**
     * What the Flow gets back for each request.
     */
    public inherited sharing class Result {
        @InvocableVariable(label='Signature ID' description='The saved signature, blank if it failed.')
        public Id signatureId;
        @InvocableVariable(label='Success' description='True when the signature was saved.')
        public Boolean success;
        @InvocableVariable(label='Error Key' description='Why it failed, as a label key.')
        public String errorKey;
    }
}
