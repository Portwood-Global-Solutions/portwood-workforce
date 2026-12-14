/**
 * The Payments part of the ProviderSlots service: checkout requests and payment results for paid
 * registrations.
 *
 * Portwood never calls out and never sees a card number. A checkout saves a Pending Payment, with
 * a fresh Correlation ID as its Request ID, and an Outgoing Provider Request, both through
 * `PW_ProviderSlotsPaymentsSystem`, so a portal guest's checkout works the same as staff's; it
 * never publishes (A32, RT-29), and `publishProviderRequests` sends the request. The
 * org's payment app or Flow answers only through `PW_RecordPaymentAction`, as a user holding the
 * `PW_Provider_Intake` custom permission, and a result must bring that ID back. A Paid result
 * confirms the registration; a Failed or Cancelled one lets the spot go.
 */
public with sharing class PW_ProviderSlotsPaymentsService implements PW_IProviderSlotsPaymentsService {
    /** The slot this part fills. */
    public static final String SLOT = 'Payment';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** The custom permission an adapter's user needs to store results. */
    public static final String INTAKE_PERMISSION = 'PW_Provider_Intake';

    private static final String PENDING = 'Pending';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    private static final String LOG_SOURCE = 'PW_ProviderSlotsPaymentsService';

    /**
     * Asks the payment provider to take payment for registrations. Each registration with an
     * amount due and Payment Status Pending gets a Pending Payment, priced from its Amount Due, and
     * an Outgoing Provider Request. A registration that already has an open Payment gets that one
     * back, not a second one; a
     * registration with nothing to pay gets an entry with no request key. An Id that is not a
     * registration refuses the whole call.
     * @param registrationIds the registrations, at most 200
     * @return one entry per registration
     */
    public List<PW_ProviderRequestResultDto> requestCheckout(List<Id> registrationIds) {
        require(registrationIds != null, PW_Exception.LABEL_VALIDATION);
        require(registrationIds.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        Checkout checkout = new Checkout(registrationIds);
        return registrationIds.isEmpty() ? new List<PW_ProviderRequestResultDto>() : checkout.run();
    }

    /**
     * Stores payment results and confirms or releases the registrations. Only a holder of the
     * `PW_Provider_Intake` custom permission may call it. Each result must bring back the
     * Correlation ID of an open Payment and move it to an allowed next status; one bad result
     * never stops the others.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordPaymentResults(List<PW_PaymentResultDto> results) {
        require(FeatureManagement.checkPermission(INTAKE_PERMISSION), PW_Exception.LABEL_NOT_AUTHORIZED);
        List<PW_PaymentResultDto> items = results ?? new List<PW_PaymentResultDto>();
        require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        PW_ProviderSlotsPaymentsSystem.Recorded recorded = PW_ProviderSlotsPaymentsSystem.recordResults(items);
        tellPayers(recorded.sends);
        return recorded.outcomes;
    }

    private static void require(Boolean condition, String labelKey) {
        if (!condition) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    private static void tellPayers(List<PW_TemplatedSendDto> sends) {
        if (sends.isEmpty()) {
            return;
        }
        try {
            String base = PW_PortalAddress.baseUrl() ?? '';
            for (PW_TemplatedSendDto send : sends) {
                send.mergeValues.put('link', base + send.mergeValues.get('link'));
            }
            PW_MessagingServices.sends().sendTemplated(sends);
        } catch (Exception error) {
            // The results are already stored; an email that fails must not undo them.
            PW_ErrorLog.log(LOG_SOURCE, error);
        }
    }

    private static String readyAdapter() {
        Map<String, PW_SlotStatusDto> bySlot = new Map<String, PW_SlotStatusDto>();
        for (PW_SlotStatusDto status : PW_ProviderSlotsServices.slots().getSlotStatuses()) {
            bySlot.put(status.slot, status);
        }
        PW_SlotStatusDto status = bySlot.get(SLOT);
        require(status?.ready == true, LABEL_NOT_READY);
        return status.adapterName ?? status.adapterKind;
    }

    /** One call to requestCheckout. */
    private inherited sharing class Checkout {
        private final List<Id> ids;
        private final Map<Id, PW_ProviderRequestResultDto> results = new Map<Id, PW_ProviderRequestResultDto>();
        private final List<PW_Payment__c> payments = new List<PW_Payment__c>();

        private Checkout(List<Id> registrationIds) {
            ids = registrationIds;
        }

        private List<PW_ProviderRequestResultDto> run() {
            String adapter = readyAdapter();
            Set<Id> wanted = new Set<Id>(ids);
            List<PW_Registration__c> registrations = PW_ProviderSlotsPaymentsSystem.selectRegistrations(wanted);
            require(registrations.size() == wanted.size(), PW_Exception.LABEL_VALIDATION);
            for (PW_Payment__c waiting : PW_ProviderSlotsPaymentsSystem.selectPendingPayments(wanted)) {
                results.put(
                    waiting.PW_Registration__c,
                    PW_ProviderSlotsPaymentsSystem.requestResult(waiting.Id, waiting.PW_Request_Id__c)
                );
            }
            for (PW_Registration__c registration : registrations) {
                plan(registration, adapter);
            }
            List<PW_ProviderRequestResultDto> sent = PW_ProviderSlotsPaymentsSystem.checkout(payments);
            for (Integer i = 0; i < sent.size(); i++) {
                results.put(payments[i].PW_Registration__c, sent[i]);
            }
            List<PW_ProviderRequestResultDto> ordered = new List<PW_ProviderRequestResultDto>();
            for (Id registrationId : ids) {
                ordered.add(results.get(registrationId));
            }
            return ordered;
        }

        private void plan(PW_Registration__c registration, String adapter) {
            PW_ProviderRequestResultDto waiting = results.get(registration.Id);
            results.put(
                registration.Id,
                waiting ?? PW_ProviderSlotsPaymentsSystem.requestResult(registration.Id, null)
            );
            Boolean payable =
                waiting == null &&
                registration.PW_Payment_Status__c == PENDING &&
                (registration.PW_Amount_Due__c ?? 0) > 0;
            if (payable) {
                payments.add(
                    new PW_Payment__c(
                        PW_Contact__c = registration.PW_Registrant__c,
                        PW_Registration__c = registration.Id,
                        PW_Purpose__c = 'Registration',
                        PW_Amount__c = registration.PW_Amount_Due__c,
                        PW_Status__c = PENDING,
                        PW_Provider__c = adapter
                    )
                );
            }
        }
    }
}
