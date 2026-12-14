/**
 * The Sends part of the Messaging service: other services ask for one email per person with
 * `sendTemplated`, and `releaseHeldSends` sends what was held (templated email held for quiet hours
 * or the daily limit, and bulk sends whose hold has passed). Bulk sends themselves are queued by
 * the Broadcasts part (MSG-007), which sets each Bulk Send's Send At and Status Scheduled.
 *
 * `PW_MessagingSendsComposer` checks each send and builds its Message. Every send is logged as a
 * Queued Message first; `PW_HeldSendJob` then hands it to Salesforce email after the caller's
 * transaction commits, so no email goes out for work that rolled back. Email is sent only through
 * Salesforce; there is no callout.
 *
 * - daily limit: a send past Salesforce's daily single-email allowance stays Queued and its row
 *   fails with PW_Error_Msg_Daily_Limit; a later release sends it.
 * - urgent mail (optOut urgent: sign-in and email-change mail) goes only through `sendUrgent`,
 *   which only PortalIdentity calls: the Code Analyzer rule PW_UrgentMailOnlyFromIdentity fails a
 *   scan that finds a call anywhere else. `sendTemplated` fails an urgent send's row with
 *   PW_Error_Validation before anything is saved, so no other service can skip a person's
 *   opt-out or quiet hours.
 */
public with sharing class PW_MessagingSendsService implements PW_IMessagingSendsService {
    /** The most sends one call takes. */
    public static final Integer MAX_SENDS = 200;
    /** Label key for a call with too many sends. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a send past the daily email allowance. */
    public static final String LABEL_DAILY_LIMIT = 'PW_Error_Msg_Daily_Limit';

    private static final Integer RELEASE_BATCH = 200;
    private static final Integer RELEASE_GRACE_MINUTES = 2;
    private static final String WRONG_PATH_DETAIL = 'Urgent templates go only through sendUrgent, and it takes no others: ';
    private static final String DAILY_LIMIT_DETAIL = 'The daily email limit was reached; this email waits for the next release.';

    /** Overrides the time in tests. */
    @TestVisible
    private static Datetime nowOverride;
    /** Overrides the remaining daily email allowance in tests. */
    @TestVisible
    private static Integer capacityOverride;

    // Which entry point a call came in by.
    private enum Path {
        ORDINARY,
        URGENT
    }

    /**
     * Logs one Queued Message per good send and queues the ones that may go out now. An urgent
     * template's row fails with PW_Error_Validation and nothing is saved for it: urgent mail goes
     * through sendUrgent.
     * @param sends the sends, at most 200
     * @return one result per send, in order; recordId is the Message
     * @throws PW_Exception PW_Error_Too_Many for more than 200 sends
     */
    public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
        return send(sends, Path.ORDINARY);
    }

    /**
     * Sends urgent mail (optOut urgent: sign-in and email-change mail) at once, past opt-outs and
     * quiet hours. Only PortalIdentity calls this; Code Analyzer (PW_UrgentMailOnlyFromIdentity)
     * fails a scan that finds a call outside force-app/core/identity. A send whose template is not
     * urgent fails its row with PW_Error_Validation. When a test has put a double in place of the
     * Sends service, the double gets the sends.
     * @param sends the sends, at most 200
     * @return one result per send, in order; recordId is the Message
     * @throws PW_Exception PW_Error_Too_Many for more than 200 sends
     */
    public static List<PW_RecordResultDto> sendUrgent(List<PW_TemplatedSendDto> sends) {
        PW_IMessagingSendsService registered = PW_MessagingServices.sends();
        if (!(registered instanceof PW_MessagingSendsService)) {
            // Only a test sets another Sends service (PW_ServiceRegistry.setOverride is test-only),
            // and its double records urgent mail the same way it records the rest.
            return registered.sendTemplated(sends);
        }
        return send(sends, Path.URGENT);
    }

    private static List<PW_RecordResultDto> send(List<PW_TemplatedSendDto> sends, Path path) {
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        if (sends?.isEmpty() ?? true) {
            return results;
        }
        if (sends.size() > MAX_SENDS) {
            throw new PW_Exception('sendTemplated takes at most ' + MAX_SENDS + ' sends').withLabelKey(LABEL_TOO_MANY);
        }
        PW_MessagingSendsComposer composer = new PW_MessagingSendsComposer(sends, now());
        Ledger ledger = new Ledger();
        for (PW_TemplatedSendDto send : sends) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.success = false;
            results.add(result);
            try {
                requirePath(send, path);
                ledger.add(new Prepared(result, composer.compose(send)));
            } catch (PW_Exception refused) {
                result.errorKey = refused.getLabelKey();
            }
        }
        ledger.applyDailyLimit(remainingDailyEmails(), canQueue());
        queueForDelivery(ledger.save(), ledger.hiddenBodies);
        return results;
    }

    // Urgent templates go only through sendUrgent, and sendUrgent takes only urgent templates.
    private static void requirePath(PW_TemplatedSendDto send, Path path) {
        Boolean urgent = PW_MessagingSendsComposer.isUrgent(send?.templateKey);
        if (urgent != (path == Path.URGENT)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, WRONG_PATH_DETAIL + send?.templateKey);
        }
    }

    /**
     * Sends held email: templated email whose person's quiet hours are over (or that waited for
     * the daily limit), and the Messages of Scheduled Bulk Sends whose Send At has come. A Bulk
     * Send whose Messages were handed to Salesforce becomes Sent.
     * @param asOf the time to release against; now when null
     * @return how many emails were handed to Salesforce
     */
    public Integer releaseHeldSends(Datetime asOf) {
        Datetime at = asOf == null ? now() : asOf;
        PW_MessagingSendsSelector selector = new PW_MessagingSendsSelector();
        List<PW_Message__c> held = selector.selectHeld(at, at.addMinutes(-RELEASE_GRACE_MINUTES), RELEASE_BATCH);
        Set<Id> contactIds = new Set<Id>();
        for (PW_Message__c message : held) {
            contactIds.add(message.PW_Contact__c);
        }
        contactIds.remove(null);
        List<PW_Message__c> ready = new PW_MessagingSendsComposer.QuietHours(at)
            .readyToSend(held, selector.selectQuietHours(contactIds));
        Integer sent = PW_HeldSendJob.deliver(ready);
        PW_HeldSendJob.markBulkSendsSent(ready);
        return sent;
    }

    @TestVisible
    private static Integer remainingDailyEmails() {
        if (capacityOverride != null) {
            return capacityOverride;
        }
        System.OrgLimit single = OrgLimits.getMap().get('SingleEmail');
        return single == null ? null : single.getLimit() - single.getValue();
    }

    private static void queueForDelivery(Set<Id> messageIds, Map<Id, String> hiddenBodies) {
        // When no job can be queued in this transaction, the Messages stay Queued and the next
        // release sends them (those with a hidden link were already failed). Bodies with their
        // hidden links travel only in the job, never in a record.
        PW_HeldSendJob.send(messageIds, hiddenBodies);
    }

    private static Boolean canQueue() {
        return PW_HeldSendJob.canSend();
    }

    private static Datetime now() {
        return nowOverride ?? Datetime.now();
    }

    /**
     * The Messages of one call: which go out now, which wait for the daily limit, and their saved
     * results.
     */
    private inherited sharing class Ledger {
        private final List<Prepared> prepared = new List<Prepared>();
        final Map<Id, String> hiddenBodies = new Map<Id, String>();

        void add(Prepared item) {
            prepared.add(item);
        }

        // Past the allowance, email waits for a release. Email with a hidden link cannot wait,
        // since the link is not stored, so it fails instead; so does any when no job can be queued.
        void applyDailyLimit(Integer allowance, Boolean canQueue) {
            Integer remaining = allowance ?? prepared.size();
            for (Prepared item : prepared) {
                Boolean overLimit = item.sendNow && remaining-- <= 0;
                if (overLimit) {
                    item.refuse(LABEL_DAILY_LIMIT, DAILY_LIMIT_DETAIL);
                }
                if (item.hiddenBody != null && !(item.sendNow && canQueue)) {
                    item.failHidden();
                }
            }
        }

        Set<Id> save() {
            Set<Id> sendNow = new Set<Id>();
            List<PW_Message__c> messages = new List<PW_Message__c>();
            for (Prepared item : prepared) {
                messages.add(item.message);
            }
            List<Database.SaveResult> saved = messages.isEmpty()
                ? new List<Database.SaveResult>()
                : PW_MessagingSendsSystem.insertMessages(messages);
            for (Integer i = 0; i < saved.size(); i++) {
                if (prepared[i].record(saved[i])) {
                    sendNow.add(saved[i].getId());
                    hiddenBodies.put(saved[i].getId(), prepared[i].hiddenBody);
                }
            }
            return sendNow;
        }
    }

    /**
     * One send on its way to the database: its Message and its result row.
     */
    private inherited sharing class Prepared {
        final PW_RecordResultDto result;
        final PW_Message__c message;
        final String hiddenBody;
        Boolean sendNow = false;
        String refusal;

        Prepared(PW_RecordResultDto result, PW_MessagingSendsComposer.Composed composed) {
            this.result = result;
            this.message = composed.message;
            this.sendNow = composed.sendNow;
            this.hiddenBody = composed.hiddenBody;
        }

        void refuse(String labelKey, String detail) {
            refusal = labelKey;
            sendNow = false;
            message.PW_Error_Detail__c = detail;
        }

        void failHidden() {
            refuse(refusal ?? PW_Exception.LABEL_UNEXPECTED, PW_HeldSendJob.UNSENT_HIDDEN_LINK);
            message.PW_Status__c = PW_HeldSendJob.STATUS_FAILED;
        }

        Boolean record(Database.SaveResult saved) {
            Boolean ok = saved.isSuccess();
            result.recordId = saved.getId();
            result.success = ok && refusal == null;
            result.errorKey = ok ? refusal : PW_Exception.LABEL_UNEXPECTED;
            return result.success && sendNow;
        }
    }
}
