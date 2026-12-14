/**
 * Hands Portwood email to Salesforce after the work that asked for it has saved.
 *
 * - Queued with Message Ids by `Messaging.sendTemplated`, it sends those Messages once the
 *   caller's transaction has committed, so no email goes out for work that rolled back.
 * - Scheduled from the job catalog, it runs each hour and calls `Messaging.releaseHeldSends`,
 *   which sends templated email held for quiet hours (they end on the hour) or the daily limit,
 *   and Bulk Sends whose hold has passed. The Broadcasts part can also queue it with a delay of up
 *   to ten minutes, so a bulk send goes out when its five-minute hold ends.
 *
 * `deliver` is where Messages leave, through `PW_EmailOutlet` (MSG-014): plain text, from the sender
 * address in Portwood Settings, never through a callout. When a job runs as the portal guest user
 * (a confirmation after a portal sign-up), the Messages are read and saved through
 * `PW_MessagingSendsSystem`. The queued work is the inner `Run` class, since Salesforce does not
 * let one class be both Queueable and Schedulable.
 *
 * Which address the email goes from is `PW_EmailOutlet`'s choice (Sender Address, MSG-015); this job
 * only adds the Org Display Name, which the outlet clears when it sets the Sender Address. A release
 * with refusals logs one entry with the count and Salesforce's status codes only (its message text
 * can hold the address). If the queued work stops on an unexpected error, its finalizer logs it once
 * and marks the job's still-Queued Messages Failed with Error Detail. Failed Messages are never sent
 * again on their own: a release takes only Queued ones.
 */
public inherited sharing class PW_HeldSendJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    /** Status of a Message handed to Salesforce. */
    public static final String STATUS_SENT = 'Sent';
    /** Status of a Message Salesforce would not send. */
    public static final String STATUS_FAILED = 'Failed';

    private static final String SOURCE = 'PW_HeldSendJob';

    // The emails of the last hand-over, so tests can read what went out.
    @TestVisible
    private static List<Messaging.SingleEmailMessage> handedOver;
    private static final Integer DETAIL_MAX_LENGTH = 255;
    /** Error Detail of a Message whose hidden link could not go out at once. */
    public static final String UNSENT_HIDDEN_LINK = 'Not sent: its link is not kept, so it cannot wait. Ask again.';
    /** Error Detail of a Message whose send stopped on an unexpected error. */
    public static final String STOPPED_BY_ERROR = 'Not sent: an unexpected error stopped the send. It is not retried; send it again if needed.';

    /**
     * Runs at the top of every hour.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 * * * ?';
    }

    /**
     * Queues the release, so a failure is logged by the job finalizer.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Run(null));
    }

    /**
     * Whether Messages saved now can be handed over in this transaction: inside a job they are
     * sent at once, otherwise a job is queued for them.
     * @return false when no job can be queued
     */
    public static Boolean canSend() {
        return System.isQueueable() || Limits.getQueueableJobs() < Limits.getLimitQueueableJobs();
    }

    /**
     * Hands saved Queued Messages over once the caller's work commits: through a queued job, or at
     * once when this already runs in a job (a job cannot queue another in a test, and the email
     * still goes out only when the job's work commits).
     * @param messageIds the Messages
     * @param hiddenBodies the full bodies kept apart from their records, by Message Id
     */
    public static void send(Set<Id> messageIds, Map<Id, String> hiddenBodies) {
        if (messageIds.isEmpty() || !canSend()) {
            return;
        }
        Run work = new Run(messageIds).withHiddenBodies(hiddenBodies);
        if (System.isQueueable()) {
            work.deliverQueued();
        } else {
            System.enqueueJob(work);
        }
    }

    /**
     * Hands Messages to Salesforce email in one call and saves each outcome: Sent with Sent At, or
     * Failed with Error Detail. Each Message's Status is also set on the record passed in. When
     * the org's daily allowance is used up, or Salesforce refuses the call (for example when email
     * deliverability is off), the Messages stay Queued for the next release and a warning is
     * logged.
     * @param messages the Messages, with address, subject, and body
     * @return how many emails Salesforce accepted
     */
    public static Integer deliver(List<PW_Message__c> messages) {
        if (messages.isEmpty() || !reserve(messages.size())) {
            return 0;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        for (PW_Message__c message : messages) {
            // The outlet sets the Sender Address (MSG-015); the job never chooses one itself.
            emails.add(toEmail(message, null, settings?.PW_Org_Display_Name__c));
        }
        handedOver = emails;
        List<PW_EmailOutlet.Result> outcomes;
        try {
            outcomes = PW_EmailOutlet.send(emails);
        } catch (System.EmailException refused) {
            PW_ErrorLog.log(SOURCE, refused);
            return 0;
        }
        return saveOutcomes(messages, outcomes);
    }

    /**
     * Marks Bulk Sends Sent once their Messages were handed to Salesforce.
     * @param released the Messages a release handled
     */
    public static void markBulkSendsSent(List<PW_Message__c> released) {
        Map<Id, PW_Broadcast__c> bulkSends = new Map<Id, PW_Broadcast__c>();
        for (PW_Message__c message : released) {
            if (message.PW_Broadcast__c != null && message.PW_Status__c == STATUS_SENT) {
                bulkSends.put(
                    message.PW_Broadcast__c,
                    new PW_Broadcast__c(Id = message.PW_Broadcast__c, PW_Status__c = STATUS_SENT)
                );
            }
        }
        if (!bulkSends.isEmpty()) {
            Database.update(bulkSends.values(), false, AccessLevel.USER_MODE);
        }
    }

    @TestVisible
    private static Integer saveOutcomes(List<PW_Message__c> messages, List<PW_EmailOutlet.Result> outcomes) {
        Datetime sentAt = Datetime.now();
        Integer sent = 0;
        Set<String> codes = new Set<String>();
        List<PW_Message__c> updates = new List<PW_Message__c>();
        for (Integer i = 0; i < outcomes.size(); i++) {
            Boolean ok = outcomes[i].sent;
            sent += ok ? 1 : 0;
            if (!ok) {
                codes.add(outcomes[i].statusCode ?? 'UNKNOWN');
            }
            messages[i].PW_Status__c = ok ? STATUS_SENT : STATUS_FAILED;
            updates.add(
                new PW_Message__c(
                    Id = messages[i].Id,
                    PW_Status__c = messages[i].PW_Status__c,
                    PW_Sent_At__c = ok ? sentAt : null,
                    PW_Error_Detail__c = ok ? null : detailOf(outcomes[i].error)
                )
            );
        }
        PW_MessagingSendsSystem.saveDelivery(updates);
        logRefusals(outcomes.size() - sent, outcomes.size(), codes);
        return sent;
    }

    // One entry per release with refusals: the count and status codes, never an address or text.
    private static void logRefusals(Integer refused, Integer total, Set<String> codes) {
        if (refused == 0) {
            return;
        }
        List<String> sorted = new List<String>(codes);
        sorted.sort();
        PW_ErrorLog.log(
            SOURCE,
            refused + ' of ' + total + ' email(s) refused by Salesforce: ' + String.join(sorted, ', '),
            PW_ErrorLog.SEVERITY_WARNING
        );
    }

    /**
     * Marks the Messages still Queued Failed with Error Detail, after an unexpected error stopped
     * their send. They are not retried.
     * @param messageIds the job's Messages
     */
    @TestVisible
    private static void failStillQueued(Set<Id> messageIds) {
        List<PW_Message__c> stuck = new List<PW_Message__c>();
        for (PW_Message__c message : PW_MessagingSendsSystem.queuedMessages(messageIds)) {
            stuck.add(
                new PW_Message__c(Id = message.Id, PW_Status__c = STATUS_FAILED, PW_Error_Detail__c = STOPPED_BY_ERROR)
            );
        }
        PW_MessagingSendsSystem.saveDelivery(stuck);
    }

    /**
     * Runs after the queued work: on an unexpected error, logs it once and fails the job's Messages
     * that are still Queued, so none is left with no trace.
     */
    @TestVisible
    private inherited sharing class FailOnError implements System.Finalizer {
        private final Set<Id> messageIds;

        /**
         * Builds the finalizer.
         * @param messageIds the job's Messages; null when it releases held email
         */
        public FailOnError(Set<Id> messageIds) {
            this.messageIds = messageIds;
        }

        /**
         * Logs an unexpected error and fails the Messages it stopped.
         * @param context the finalizer context
         */
        public void execute(System.FinalizerContext context) {
            if (context.getResult() != System.ParentJobResult.UNHANDLED_EXCEPTION) {
                return;
            }
            PW_ErrorLog.log(SOURCE, context.getException(), context.getAsyncApexJobId());
            failStillQueued(messageIds);
        }
    }

    @TestVisible
    private static Messaging.SingleEmailMessage toEmail(PW_Message__c message, Id senderId, String senderName) {
        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(new List<String>{ message.PW_Email_Address__c });
        email.setSubject(message.PW_Subject__c);
        email.setPlainTextBody(message.PW_Body__c);
        email.setSaveAsActivity(false);
        email.setUseSignature(false);
        if (senderId != null) {
            email.setOrgWideEmailAddressId(senderId);
        } else if (String.isNotBlank(senderName)) {
            email.setSenderDisplayName(senderName);
        }
        return email;
    }

    @TestVisible
    private static String firstError(List<Messaging.SendEmailError> errors) {
        return detailOf(errors == null || errors.isEmpty() ? null : errors[0].getMessage());
    }

    private static String detailOf(String error) {
        return (String.isBlank(error) ? 'Salesforce did not send this email.' : error).abbreviate(DETAIL_MAX_LENGTH);
    }

    private static Boolean reserve(Integer count) {
        try {
            PW_EmailOutlet.reserve(count);
            return true;
        } catch (System.HandledException error) {
            PW_ErrorLog.log(
                SOURCE,
                'The daily email limit is reached; ' + count + ' email(s) stay Queued for the next release',
                PW_ErrorLog.SEVERITY_WARNING
            );
            return false;
        }
    }

    /**
     * The queued work: sends the Messages it was given, or releases held email.
     */
    public inherited sharing class Run implements Queueable {
        private final Set<Id> messageIds;
        private Map<Id, String> hiddenBodies = new Map<Id, String>();

        /**
         * Builds the work.
         * @param messageIds the Queued Messages to send; null to release held email instead
         */
        public Run(Set<Id> messageIds) {
            this.messageIds = messageIds;
        }

        /**
         * Gives the bodies with their hidden links (sign-in and verify links), by Message Id. They
         * live only in this job, never in a record; the stored body shows them hidden.
         * @param bodies the bodies with their hidden links
         * @return this job
         */
        public Run withHiddenBodies(Map<Id, String> bodies) {
            hiddenBodies = bodies ?? new Map<Id, String>();
            return this;
        }

        /**
         * Sends the Messages, or releases held email, with the job finalizer logging a failure.
         * @param context the queueable context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new FailOnError(messageIds));
            if (messageIds == null) {
                PW_MessagingServices.sends().releaseHeldSends(Datetime.now());
            } else {
                deliverQueued();
            }
        }

        /**
         * Sends this job's Messages, with their kept-apart bodies, and fails a Message with a
         * hidden link that did not go out.
         */
        public void deliverQueued() {
            List<PW_Message__c> messages = PW_MessagingSendsSystem.queuedMessages(messageIds);
            for (PW_Message__c message : messages) {
                message.PW_Body__c = hiddenBodies.get(message.Id) ?? message.PW_Body__c;
            }
            deliver(messages);
            failUnsentHiddenLinks(messages);
        }

        // A Message whose hidden link could not go out now fails: a later release has only the
        // hidden body.
        private void failUnsentHiddenLinks(List<PW_Message__c> messages) {
            List<PW_Message__c> unsent = new List<PW_Message__c>();
            for (PW_Message__c message : messages) {
                if (
                    hiddenBodies.get(message.Id) != null &&
                    message.PW_Status__c != STATUS_SENT &&
                    message.PW_Status__c != STATUS_FAILED
                ) {
                    unsent.add(
                        new PW_Message__c(
                            Id = message.Id,
                            PW_Status__c = STATUS_FAILED,
                            PW_Error_Detail__c = UNSENT_HIDDEN_LINK
                        )
                    );
                }
            }
            PW_MessagingSendsSystem.saveDelivery(unsent);
        }
    }
}
