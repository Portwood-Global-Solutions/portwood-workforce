/**
 * The Payments part of the ProviderSlots service: checkout requests and payment results for paid
 * registrations.
 *
 * Portwood never calls out and never sees a card number. A checkout saves a Pending Payment and
 * publishes a Provider Request event with a fresh Correlation ID, saved as the Payment's Request
 * ID. The org's payment app or Flow answers only through `PW_RecordPaymentAction`, and a result
 * must bring that ID back. A Paid result confirms the registration; a Failed or Cancelled one lets
 * the spot go.
 */
public with sharing class PW_ProviderSlotsPaymentsService implements PW_IProviderSlotsPaymentsService {
    /** The slot this part fills. */
    public static final String SLOT = 'Payment';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;

    private static final String PENDING = 'Pending';
    private static final String PAID = 'Paid';
    private static final String REFUNDED = 'Refunded';
    private static final String FAILED = 'Failed';
    private static final String CANCELLED = 'Cancelled';
    private static final Set<String> RESULT_STATUSES = new Set<String>{ PENDING, PAID, REFUNDED, FAILED, CANCELLED };
    /** The results a Payment still takes in each status: a Paid one can only be refunded. */
    private static final Map<String, Set<String>> NEXT_BY_STATUS = new Map<String, Set<String>>{
        PENDING => RESULT_STATUSES,
        PAID => new Set<String>{ REFUNDED }
    };
    private static final Map<String, String> REGISTRATION_PAYMENT_STATUS = new Map<String, String>{
        PENDING => PENDING,
        PAID => PAID,
        REFUNDED => REFUNDED,
        FAILED => FAILED,
        CANCELLED => FAILED
    };
    private static final Map<String, String> REGISTRATION_STATUS = new Map<String, String>{
        PAID => 'Registered',
        FAILED => CANCELLED,
        CANCELLED => CANCELLED
    };
    private static final Map<String, String> TEMPLATE_BY_STATUS = new Map<String, String>{
        PAID => 'PW_Payment_Received',
        FAILED => 'PW_Payment_Failed',
        CANCELLED => 'PW_Payment_Failed'
    };
    private static final Map<String, String> PAGE_BY_STATUS = new Map<String, String>{
        PAID => '/#/tickets',
        FAILED => '/#/events',
        CANCELLED => '/#/events'
    };
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    private static final String LABEL_UNKNOWN = 'PW_Error_Prv_Unknown_Request';
    private static final String LABEL_REPLAYED = 'PW_Error_Prv_Replayed_Result';
    private static final Map<Boolean, String> ERROR_BY_SAVED = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_NOT_AUTHORIZED
    };
    private static final Map<Boolean, String> UNKNOWN_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => LABEL_UNKNOWN
    };
    private static final Map<Boolean, String> INVALID_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };
    private static final Map<Boolean, String> REPLAYED_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => LABEL_REPLAYED
    };
    private static final String LOG_SOURCE = 'PW_ProviderSlotsPaymentsService';

    /**
     * Asks the payment provider to take payment for registrations. Each registration with an
     * amount due and Payment Status Pending gets a Pending Payment and a Provider Request event. A
     * registration that already has a checkout waiting gets that one back, not a second one; a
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
     * Stores payment results and confirms or releases the registrations. Each result must bring
     * back the Correlation ID Portwood sent; one bad result never stops the others.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordPaymentResults(List<PW_PaymentResultDto> results) {
        return new Intake(results).run();
    }

    private static void require(Boolean condition, String labelKey) {
        if (!condition) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    // Marks the rows whose save failed, and returns the ones that saved.
    private static List<Accepted> keep(List<Accepted> rows, List<Database.SaveResult> saved) {
        Map<Boolean, List<Accepted>> bySaved = new Map<Boolean, List<Accepted>>{
            true => new List<Accepted>(),
            false => new List<Accepted>()
        };
        for (Integer i = 0; i < saved.size(); i++) {
            rows[i].row.success = saved[i].isSuccess();
            rows[i].row.errorKey = ERROR_BY_SAVED.get(saved[i].isSuccess());
            bySaved.get(saved[i].isSuccess()).add(rows[i]);
        }
        return bySaved.get(true);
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

    private static PW_ProviderRequestResultDto requestResult(Id recordId, String requestKey) {
        PW_ProviderRequestResultDto row = new PW_ProviderRequestResultDto();
        row.requestKey = requestKey;
        row.slot = SLOT;
        row.recordId = recordId;
        row.action = 'Checkout';
        row.published = false;
        return row;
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
                results.put(waiting.PW_Registration__c, requestResult(waiting.Id, waiting.PW_Request_Id__c));
            }
            for (PW_Registration__c registration : registrations) {
                plan(registration, adapter);
            }
            PW_ProviderSlotsPaymentsSystem.insertPayments(payments);
            publish(adapter);
            List<PW_ProviderRequestResultDto> ordered = new List<PW_ProviderRequestResultDto>();
            for (Id registrationId : ids) {
                ordered.add(results.get(registrationId));
            }
            return ordered;
        }

        private void plan(PW_Registration__c registration, String adapter) {
            PW_ProviderRequestResultDto waiting = results.get(registration.Id);
            results.put(registration.Id, waiting ?? requestResult(registration.Id, null));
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
                        PW_Provider__c = adapter,
                        PW_Request_Id__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128))
                    )
                );
            }
        }

        private void publish(String adapter) {
            List<PW_Provider_Request__e> events = new List<PW_Provider_Request__e>();
            List<PW_ProviderRequestResultDto> rows = new List<PW_ProviderRequestResultDto>();
            for (PW_Payment__c payment : payments) {
                PW_ProviderRequestResultDto row = requestResult(payment.Id, payment.PW_Request_Id__c);
                results.put(payment.PW_Registration__c, row);
                rows.add(row);
                events.add(
                    new PW_Provider_Request__e(
                        PW_Slot__c = SLOT,
                        PW_Adapter_Name__c = adapter,
                        PW_Action__c = 'Checkout',
                        PW_Record_Id__c = payment.Id,
                        PW_Correlation_Id__c = payment.PW_Request_Id__c,
                        PW_Payload_Json__c = JSON.serialize(
                            new Map<String, Object>{
                                'amount' => payment.PW_Amount__c,
                                'registrationId' => payment.PW_Registration__c
                            }
                        )
                    )
                );
            }
            List<Database.SaveResult> published = EventBus.publish(events);
            for (Integer i = 0; i < published.size(); i++) {
                rows[i].published = published[i].isSuccess();
            }
        }
    }

    /** One call to recordPaymentResults. */
    private inherited sharing class Intake {
        private final List<PW_PaymentResultDto> items;
        private final Map<String, PW_Payment__c> byKey = new Map<String, PW_Payment__c>();
        private final Set<String> used = new Set<String>();
        private final List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        private final List<Accepted> accepted = new List<Accepted>();

        private Intake(List<PW_PaymentResultDto> results) {
            this.items = results ?? new List<PW_PaymentResultDto>();
            require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        }

        private List<PW_RecordResultDto> run() {
            Set<String> keys = new Set<String>();
            for (PW_PaymentResultDto item : items) {
                keys.add(item?.requestKey);
            }
            for (PW_Payment__c payment : new PW_ProviderSlotsPaymentsSelector().selectByRequestIds(keys)) {
                byKey.put(payment.PW_Request_Id__c, payment);
            }
            for (PW_PaymentResultDto item : items) {
                judge(item);
            }
            tellPayers(save());
            return outcomes;
        }

        private void judge(PW_PaymentResultDto item) {
            PW_Payment__c payment = byKey.get(item?.requestKey);
            String errorKey = unknown(item, payment) ?? invalid(item) ?? replayed(item, payment);
            PW_RecordResultDto row = new PW_RecordResultDto();
            row.recordId = payment?.Id;
            row.success = errorKey == null;
            row.errorKey = errorKey;
            outcomes.add(row);
            if (row.success) {
                used.add(item.requestKey);
                accepted.add(new Accepted(payment, item, row));
            }
        }

        private String unknown(PW_PaymentResultDto item, PW_Payment__c payment) {
            Boolean known =
                payment != null &&
                (item.registrationId ?? payment.PW_Registration__c) == payment.PW_Registration__c;
            return UNKNOWN_IF_FALSE.get(known);
        }

        private String invalid(PW_PaymentResultDto item) {
            Boolean valid = RESULT_STATUSES.contains(item.status) && (item.providerReference?.length() ?? 0) <= 255;
            return INVALID_IF_FALSE.get(valid);
        }

        private String replayed(PW_PaymentResultDto item, PW_Payment__c payment) {
            Boolean open = NEXT_BY_STATUS.get(payment.PW_Status__c)?.contains(item.status) == true;
            return REPLAYED_IF_FALSE.get(open && !used.contains(item.requestKey));
        }

        // Saves the Payments first, then the registrations whose Payment saved.
        private List<Accepted> save() {
            List<PW_Payment__c> payments = new List<PW_Payment__c>();
            for (Accepted one : accepted) {
                payments.add(one.payment);
            }
            Map<Boolean, List<Accepted>> byHasRegistration = new Map<Boolean, List<Accepted>>{
                true => new List<Accepted>(),
                false => new List<Accepted>()
            };
            for (Accepted one : keep(accepted, Database.update(payments, false, AccessLevel.USER_MODE))) {
                byHasRegistration.get(one.registration != null).add(one);
            }
            List<PW_Registration__c> registrations = new List<PW_Registration__c>();
            for (Accepted one : byHasRegistration.get(true)) {
                registrations.add(one.registration);
            }
            List<Accepted> saved = byHasRegistration.get(false);
            saved.addAll(
                keep(byHasRegistration.get(true), Database.update(registrations, false, AccessLevel.USER_MODE))
            );
            return saved;
        }

        private void tellPayers(List<Accepted> saved) {
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Accepted one : saved) {
                one.addMessage(sends);
            }
            if (sends.isEmpty()) {
                return;
            }
            try {
                PW_MessagingServices.sends().sendTemplated(withLinks(sends));
            } catch (Exception error) {
                // The results are already stored; an email that fails must not undo them.
                PW_ErrorLog.log(LOG_SOURCE, error);
            }
        }

        private List<PW_TemplatedSendDto> withLinks(List<PW_TemplatedSendDto> sends) {
            String base = PW_PortalAddress.baseUrl() ?? '';
            for (PW_TemplatedSendDto send : sends) {
                send.mergeValues.put('link', base + send.mergeValues.get('link'));
            }
            return sends;
        }
    }

    /** One accepted result: the changes to its Payment and registration, and its outcome row. */
    private inherited sharing class Accepted {
        private final PW_Payment__c found;
        private final PW_PaymentResultDto item;
        private final PW_RecordResultDto row;
        private final PW_Payment__c payment;
        private PW_Registration__c registration;

        private Accepted(PW_Payment__c found, PW_PaymentResultDto item, PW_RecordResultDto row) {
            this.found = found;
            this.item = item;
            this.row = row;
            payment = new PW_Payment__c(
                Id = found.Id,
                PW_Status__c = item.status,
                PW_Provider_Ref__c = item.providerReference ?? found.PW_Provider_Ref__c
            );
            Map<String, Map<SObjectField, Object>> changesByStatus = new Map<String, Map<SObjectField, Object>>{
                PAID => new Map<SObjectField, Object>{
                    PW_Payment__c.PW_Paid_On__c => Datetime.now(),
                    PW_Payment__c.PW_Amount__c => amount()
                },
                REFUNDED => new Map<SObjectField, Object>{ PW_Payment__c.PW_Refunded_Amount__c => amount() }
            };
            Map<SObjectField, Object> changes = changesByStatus.get(item.status) ?? new Map<SObjectField, Object>();
            for (SObjectField field : changes.keySet()) {
                payment.put(field, changes.get(field));
            }
            if (found.PW_Registration__c != null) {
                registration = new PW_Registration__c(
                    Id = found.PW_Registration__c,
                    PW_Payment_Status__c = REGISTRATION_PAYMENT_STATUS.get(item.status),
                    PW_Status__c = REGISTRATION_STATUS.get(item.status) ?? found.PW_Registration__r.PW_Status__c,
                    PW_Payment_Ref__c = item.providerReference ?? found.PW_Registration__r.PW_Payment_Ref__c
                );
            }
        }

        private Decimal amount() {
            return item.amount ?? found.PW_Amount__c;
        }

        private void addMessage(List<PW_TemplatedSendDto> sends) {
            if (!TEMPLATE_BY_STATUS.containsKey(item.status)) {
                return;
            }
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = found.PW_Contact__c;
            send.templateKey = TEMPLATE_BY_STATUS.get(item.status);
            send.relatedRecordId = found.PW_Registration__c;
            send.mergeValues = new Map<String, String>{
                'event' => found.PW_Registration__r?.PW_Event__r?.Name,
                'amount' => String.valueOf(amount()?.setScale(2)),
                'link' => PAGE_BY_STATUS.get(item.status)
            };
            sends.add(send);
        }
    }
}
