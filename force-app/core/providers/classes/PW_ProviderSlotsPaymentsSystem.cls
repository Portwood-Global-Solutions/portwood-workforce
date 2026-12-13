/**
 * The Payment work only Portwood itself may do, for `PW_ProviderSlotsPaymentsService`: read the
 * registrations a checkout is for, save the Pending Payments, publish their Provider Requests, and
 * store the results an adapter sends back.
 *
 * Why system mode and without sharing: checkout is asked for by other Portwood services (event
 * registration), most often while a volunteer or a member of the public registers in the portal.
 * Those people have no object access at all, no permission set may create Payments, and the person
 * registering may not share the event's records. A Payment's Request ID is read-only for every
 * permission set (systemManaged in the score), so no person can forge a Correlation ID. The calling
 * service has already limited the registration Ids to the person it resolved; this class reads only
 * those registrations, writes only new Pending Payments for them, and each event carries only that
 * Payment's own Id, amount, and registration. Results come in as the user the adapter runs as, who
 * holds no Payment access: the service lets only a holder of the `PW_Provider_Intake` custom
 * permission reach `recordResults`, and a result is stored only when its Correlation ID matches an
 * open Payment and its status is an allowed next step.
 */
public without sharing class PW_ProviderSlotsPaymentsSystem {
    private static final String SLOT = 'Payment';
    private static final String PENDING = 'Pending';
    private static final String PAID = 'Paid';
    private static final String REFUNDED = 'Refunded';
    private static final String FAILED = 'Failed';
    private static final String CANCELLED = 'Cancelled';
    /** The statuses an open Payment may move to: a Pending one settles, a Paid one can only be refunded. */
    private static final Map<String, Set<String>> NEXT_BY_STATUS = new Map<String, Set<String>>{
        PENDING => new Set<String>{ PAID, FAILED, CANCELLED },
        PAID => new Set<String>{ REFUNDED }
    };
    private static final Map<String, String> REGISTRATION_PAYMENT_STATUS = new Map<String, String>{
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
    private static final Map<Boolean, String> ERROR_BY_SAVED = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };
    private static final Map<Boolean, String> UNKNOWN_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Unknown_Request'
    };
    private static final Map<Boolean, String> REPLAYED_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Replayed_Result'
    };
    private static final Map<Boolean, String> INVALID_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };
    private static final Map<Boolean, String> BAD_CHANGE_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Bad_Status_Change'
    };

    /**
     * The registrations to take payment for.
     * @param registrationIds the registrations
     * @return each registration with its registrant, amount due, and payment status
     */
    public static List<PW_Registration__c> selectRegistrations(Set<Id> registrationIds) {
        return [
            SELECT Id, PW_Registrant__c, PW_Amount_Due__c, PW_Payment_Status__c
            FROM PW_Registration__c
            WHERE Id IN :registrationIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }

    /**
     * Checkouts already asked for and still waiting on the provider, so a registration never gets
     * two at once.
     * @param registrationIds the registrations
     * @return the Pending Payments that carry a Request ID
     */
    public static List<PW_Payment__c> selectPendingPayments(Set<Id> registrationIds) {
        return [
            SELECT Id, PW_Registration__c, PW_Request_Id__c
            FROM PW_Payment__c
            WHERE PW_Registration__c IN :registrationIds AND PW_Status__c = :PENDING AND PW_Request_Id__c != NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT 2000
        ];
    }

    /**
     * Saves new Pending Payments, each with a fresh Correlation ID as its Request ID, and publishes
     * a checkout request for each.
     * @param payments the payments, not yet saved
     * @param adapter the adapter that fills the slot
     * @return one entry per payment, in order
     */
    public static List<PW_ProviderRequestResultDto> checkout(List<PW_Payment__c> payments, String adapter) {
        List<PW_ProviderRequestResultDto> rows = new List<PW_ProviderRequestResultDto>();
        if (payments.isEmpty()) {
            return rows;
        }
        for (PW_Payment__c payment : payments) {
            payment.PW_Request_Id__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        }
        Database.insert(payments, AccessLevel.SYSTEM_MODE);
        List<PW_Provider_Request__e> events = new List<PW_Provider_Request__e>();
        for (PW_Payment__c payment : payments) {
            rows.add(requestResult(payment.Id, payment.PW_Request_Id__c));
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
        return rows;
    }

    /**
     * Builds the entry `requestCheckout` returns for one registration or Payment.
     * @param recordId the Payment, or the registration when nothing is owed
     * @param requestKey its Correlation ID, or null when none was sent
     * @return the entry, not yet published
     */
    public static PW_ProviderRequestResultDto requestResult(Id recordId, String requestKey) {
        PW_ProviderRequestResultDto row = new PW_ProviderRequestResultDto();
        row.requestKey = requestKey;
        row.slot = SLOT;
        row.recordId = recordId;
        row.action = 'Checkout';
        row.published = false;
        return row;
    }

    /**
     * Stores payment results and confirms or releases the registrations. A result is stored only
     * when its Correlation ID matches an open Payment, it names no other registration, the Payment
     * has not already taken a result in this call, and its status is an allowed next step.
     * @param items the results, at most 200, already checked by the caller
     * @return the outcome per result, and the email to each payer whose result was stored
     */
    public static Recorded recordResults(List<PW_PaymentResultDto> items) {
        return new Intake(items).run();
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

    /** What `recordResults` did. */
    public class Recorded {
        /** One outcome per result, in order. */
        public List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        /** The emails to send; each link is a portal page, without the portal address. */
        public List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    }

    /** One call to recordResults. */
    private without sharing class Intake {
        private final List<PW_PaymentResultDto> items;
        private final Map<String, PW_Payment__c> byKey = new Map<String, PW_Payment__c>();
        private final Set<String> used = new Set<String>();
        private final Recorded recorded = new Recorded();
        private final List<Accepted> accepted = new List<Accepted>();

        private Intake(List<PW_PaymentResultDto> items) {
            this.items = items;
        }

        private Recorded run() {
            Set<String> keys = new Set<String>();
            for (PW_PaymentResultDto item : items) {
                keys.add(item?.requestKey);
            }
            keys.remove(null);
            for (PW_Payment__c payment : [
                SELECT
                    Id,
                    PW_Status__c,
                    PW_Amount__c,
                    PW_Contact__c,
                    PW_Request_Id__c,
                    PW_Provider_Ref__c,
                    PW_Registration__c,
                    PW_Registration__r.PW_Status__c,
                    PW_Registration__r.PW_Payment_Ref__c,
                    PW_Registration__r.PW_Event__r.Name
                FROM PW_Payment__c
                WHERE PW_Request_Id__c IN :keys
                WITH SYSTEM_MODE
                LIMIT 200
            ]) {
                byKey.put(payment.PW_Request_Id__c, payment);
            }
            for (PW_PaymentResultDto item : items) {
                judge(item);
            }
            for (Accepted one : save()) {
                one.addMessage(recorded.sends);
            }
            return recorded;
        }

        private void judge(PW_PaymentResultDto item) {
            PW_Payment__c payment = byKey.get(item?.requestKey);
            String errorKey = unknown(item, payment) ?? replayed(item, payment) ?? badChange(item, payment) ??
                invalid(item, payment);
            PW_RecordResultDto row = new PW_RecordResultDto();
            row.recordId = payment?.Id;
            row.success = errorKey == null;
            row.errorKey = errorKey;
            recorded.outcomes.add(row);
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

        // A Payment already in the status the result brings, or already answered in this call.
        private String replayed(PW_PaymentResultDto item, PW_Payment__c payment) {
            return REPLAYED_IF_FALSE.get(item.status != payment.PW_Status__c && !used.contains(item.requestKey));
        }

        // An allowed next step for the Payment's status; a closed Payment takes none.
        private String badChange(PW_PaymentResultDto item, PW_Payment__c payment) {
            Set<String> allowed = NEXT_BY_STATUS.get(payment.PW_Status__c) ?? new Set<String>();
            return BAD_CHANGE_IF_FALSE.get(allowed.contains(item.status));
        }

        // A reference that fits the field.
        private String invalid(PW_PaymentResultDto item, PW_Payment__c payment) {
            return INVALID_IF_FALSE.get((item.providerReference?.length() ?? 0) <= 255);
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
            for (Accepted one : keep(accepted, Database.update(payments, false, AccessLevel.SYSTEM_MODE))) {
                byHasRegistration.get(one.registration != null).add(one);
            }
            List<PW_Registration__c> registrations = new List<PW_Registration__c>();
            for (Accepted one : byHasRegistration.get(true)) {
                registrations.add(one.registration);
            }
            List<Accepted> saved = byHasRegistration.get(false);
            saved.addAll(
                keep(byHasRegistration.get(true), Database.update(registrations, false, AccessLevel.SYSTEM_MODE))
            );
            return saved;
        }
    }

    /** One accepted result: the changes to its Payment and registration, and its outcome row. */
    private without sharing class Accepted {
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
