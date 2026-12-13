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
    private static final String DAILY_LIMIT_DETAIL = 'The daily email limit was reached; this email waits for the next release.';

    /** Overrides the time in tests. */
    @TestVisible
    private static Datetime nowOverride;
    /** Overrides the remaining daily email allowance in tests. */
    @TestVisible
    private static Integer capacityOverride;

    /**
     * Logs one Queued Message per good send and queues the ones that may go out now.
     * @param sends the sends, at most 200
     * @return one result per send, in order; recordId is the Message
     * @throws PW_Exception PW_Error_Too_Many for more than 200 sends
     */
    public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        if (sends == null || sends.isEmpty()) {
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
                ledger.add(new Prepared(result, composer.compose(send)));
            } catch (PW_Exception refused) {
                result.errorKey = refused.getLabelKey();
            }
        }
        ledger.applyDailyLimit(remainingDailyEmails());
        queueForDelivery(ledger.save());
        return results;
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

    private static void queueForDelivery(Set<Id> messageIds) {
        // When no Queueable slot is left in this transaction, the Messages stay Queued and the
        // next release sends them.
        if (!messageIds.isEmpty() && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new PW_HeldSendJob.Run(messageIds));
        }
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

        void add(Prepared item) {
            prepared.add(item);
        }

        void applyDailyLimit(Integer allowance) {
            Integer remaining = allowance;
            for (Prepared item : prepared) {
                if (item.sendNow && remaining != null) {
                    item.overLimit = remaining <= 0;
                    item.sendNow = !item.overLimit;
                    remaining--;
                }
                if (item.overLimit) {
                    item.message.PW_Error_Detail__c = DAILY_LIMIT_DETAIL;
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
        Boolean sendNow = false;
        Boolean overLimit = false;

        Prepared(PW_RecordResultDto result, PW_MessagingSendsComposer.Composed composed) {
            this.result = result;
            this.message = composed.message;
            this.sendNow = composed.sendNow;
        }

        Boolean record(Database.SaveResult saved) {
            Boolean ok = saved.isSuccess();
            result.recordId = saved.getId();
            result.success = ok && !overLimit;
            if (overLimit) {
                result.errorKey = LABEL_DAILY_LIMIT;
            }
            if (!ok) {
                result.errorKey = PW_Exception.LABEL_UNEXPECTED;
            }
            return result.success && sendNow;
        }
    }
}
