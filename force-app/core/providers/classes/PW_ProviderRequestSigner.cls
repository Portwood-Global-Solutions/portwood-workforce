/**
 * Signs Provider Request events and checks a received one (A32, RT-21). No permission set may
 * create the event, so only Portwood publishes it, but an adapter should still check that a
 * request it acts on came from Portwood and was not changed on the way.
 *
 * The signature is the HMAC-SHA256, in hex, of the slot, adapter name, action, record ID,
 * Correlation ID, and details, joined by new lines (a blank field counts as empty text). Its key is
 * the HMAC-SHA256 of the text `provider-request` under the org's sign-in pepper, so the pepper
 * itself signs nothing but sign-in codes. The key is kept only in memory for the transaction; it
 * is never saved, logged, or returned.
 */
public inherited sharing class PW_ProviderRequestSigner {
    private static final String KEY_PURPOSE = 'provider-request';
    private static final String SEPARATOR = '\n';
    private static String signingKey;

    /**
     * Sets a request's Signature from its other fields.
     * @param request the request, with every field it will be published with
     * @return the same request, signed
     */
    public static PW_Provider_Request__e sign(PW_Provider_Request__e request) {
        request.PW_Signature__c = signatureOf(request);
        return request;
    }

    /**
     * Whether a received request carries the signature Portwood would give it. Compares in
     * constant time. An Apex adapter calls this before it acts on a request.
     * @param request the received request
     * @return true only when the request is signed and no signed field changed
     */
    public static Boolean isValid(PW_Provider_Request__e request) {
        if (request == null || String.isBlank(request.PW_Signature__c)) {
            return false;
        }
        return PW_Digest.constantTimeEquals(request.PW_Signature__c.toLowerCase(), signatureOf(request));
    }

    private static String signatureOf(PW_Provider_Request__e request) {
        List<String> parts = new List<String>();
        for (
            String part : new List<String>{
                request.PW_Slot__c,
                request.PW_Adapter_Name__c,
                request.PW_Action__c,
                request.PW_Record_Id__c,
                request.PW_Correlation_Id__c,
                request.PW_Payload_Json__c
            }
        ) {
            parts.add(part ?? '');
        }
        return PW_Digest.hmacSha256Hex(String.join(parts, SEPARATOR), key());
    }

    private static String key() {
        if (signingKey == null) {
            signingKey = PW_Digest.hmacSha256Hex(KEY_PURPOSE, PW_IdentitySystem.pepper());
        }
        return signingKey;
    }
}
