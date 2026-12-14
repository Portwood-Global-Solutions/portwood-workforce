/**
 * The one helper every provider part calls to save a request for an outside provider (A32,
 * RT-21). No part publishes PW_Provider_Request__e itself: it saves an Outgoing Provider Request
 * here, and the packaged flow PW_Provider_Request_Publish sends it, signed, as the Automated
 * Process user (`ProviderSlots.publishProviderRequests`).
 *
 * Each request gets a new 128-bit random Correlation ID, made when the request is built, so a part
 * can save it as its record's Request ID in the same save as the record. Each request names the
 * adapter that is active for its slot when it is built.
 */
public inherited sharing class PW_ProviderRequestOutbox {
    private static final String KIND_MANUAL = 'Manual';
    private static final Integer CORRELATION_BITS = 128;

    /**
     * Builds and saves one request.
     * @param slot Background Check, Payment, Donation, or Stipend
     * @param action what is asked, such as Order, Checkout, Send, or Test
     * @param recordId the Portwood record it is about, or null for a test
     * @param details extra details for the adapter, or null; never card or bank numbers
     * @return the request's Correlation ID
     */
    public static String save(String slot, String action, Id recordId, Map<String, Object> details) {
        Request request = request(slot, action, details);
        request.recordId = recordId;
        save(new List<Request>{ request });
        return request.correlationId;
    }

    /**
     * Builds a request, with its Correlation ID and the slot's active adapter, without saving it.
     * @param slot Background Check, Payment, Donation, or Stipend
     * @param action what is asked
     * @param details extra details for the adapter, or null
     * @return the request; set recordId once the record is saved, then save it
     */
    public static Request request(String slot, String action, Map<String, Object> details) {
        return new Request(slot, adapterFor(slot), action, details);
    }

    /**
     * Saves requests built by `request`, in one save.
     * @param requests the requests
     * @return their Correlation IDs, in order
     */
    public static List<String> save(List<Request> requests) {
        List<String> correlationIds = new List<String>();
        List<PW_Provider_Outbox__c> rows = new List<PW_Provider_Outbox__c>();
        for (Request request : requests) {
            correlationIds.add(request.correlationId);
            rows.add(request.toRow());
        }
        PW_ProviderSlotsRequestsSystem.save(rows);
        return correlationIds;
    }

    /**
     * The name of the adapter that fills a slot: its Flow or class, else its adapter name, else
     * its kind. Manual when no adapter is active.
     * @param slot the slot
     * @return the adapter name
     */
    public static String adapterFor(String slot) {
        PW_Provider_Adapter__mdt active;
        for (PW_Provider_Adapter__mdt adapter : PW_Provider_Adapter__mdt.getAll().values()) {
            Boolean matches = adapter.PW_Active__c && adapter.PW_Slot__c == slot;
            Boolean first = active == null || adapter.DeveloperName < active.DeveloperName;
            if (matches && first) {
                active = adapter;
            }
        }
        String handler = active?.PW_Handler_Class__c?.trim();
        String kind = String.isBlank(active?.PW_Kind__c) ? KIND_MANUAL : active.PW_Kind__c;
        return String.isNotBlank(handler) ? handler : (active?.PW_Adapter_Name__c ?? kind);
    }

    /** One request to save. */
    public class Request {
        /** The slot the request is for. */
        public final String slot;
        /** The adapter active for the slot when the request was built. */
        public final String adapterName;
        /** What is asked. */
        public final String action;
        /** Extra details for the adapter, or null. */
        public final Map<String, Object> details;
        /** The ID the adapter must send back. The record keeps it as its Request ID. */
        public final String correlationId;
        /** The Portwood record the request is about; null for a test request. */
        public Id recordId;

        private Request(String slot, String adapterName, String action, Map<String, Object> details) {
            this.slot = slot;
            this.adapterName = adapterName;
            this.action = action;
            this.details = details;
            this.correlationId = EncodingUtil.convertToHex(Crypto.generateAesKey(CORRELATION_BITS));
        }

        private PW_Provider_Outbox__c toRow() {
            return new PW_Provider_Outbox__c(
                PW_Slot__c = slot,
                PW_Adapter_Name__c = adapterName,
                PW_Action__c = action,
                PW_Record_Id__c = recordId,
                PW_Correlation_Id__c = correlationId,
                PW_Payload_Json__c = details == null ? null : JSON.serialize(details)
            );
        }
    }
}
