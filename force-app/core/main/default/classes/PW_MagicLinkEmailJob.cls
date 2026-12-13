/**
 * Sends magic-link sign-in emails after the request that created the challenge has saved.
 * `PW_MagicLinkService.requestLink` queues one job per request, for known and unknown addresses
 * alike, so both take the same time; the job for an unknown address has nothing to send.
 *
 * The job runs as whoever asked for the link, usually the portal guest user, who cannot read
 * Contacts and must not be given that access. So the email goes to an address, not to a Contact
 * record (`setTargetObjectId` needs the sender to see the Contact; red team RT-03): the address is
 * read through `PW_IdentitySystem` and used only when it still digests to the address the
 * volunteer typed. The sign-in link is built here from the portal's address (red team RT-08).
 *
 * Sending stops for the day once the org has sent Sign-In Emails per Day (Portwood Settings,
 * default 1000) or when the org's daily email allowance would run out (red team RT-07); each skip
 * is logged as a warning.
 *
 * The subject and body come from custom labels `PW_Email_Magic_Link_Subject` and
 * `PW_Email_Magic_Link_Body` (body placeholders: {0} code, {1} sign-in link, {2} minutes valid).
 * If a label is missing, or the portal's address is unknown, nothing is sent and the problem is
 * logged.
 */
public inherited sharing class PW_MagicLinkEmailJob implements Queueable {
    /** Label with the email subject. */
    public static final String SUBJECT_LABEL = 'PW_Email_Magic_Link_Subject';
    /** Label with the email body. */
    public static final String BODY_LABEL = 'PW_Email_Magic_Link_Body';
    /** Sign-in emails sent per day for the whole org when Portwood Settings leave it blank. */
    public static final Integer DEFAULT_DAILY_EMAILS = 1000;
    /** Rate-limit subject that counts every sign-in email the org sends in a day. */
    public static final String DAILY_SEND_KEY = 'send:all:day';

    private static final String SOURCE = 'PW_MagicLinkEmailJob.execute';
    private static final String SETTINGS_RECORD = 'Default';

    private final List<Delivery> deliveries;

    /**
     * Builds the job.
     * @param deliveries the emails to send; may be empty
     */
    public PW_MagicLinkEmailJob(List<Delivery> deliveries) {
        this.deliveries = deliveries == null ? new List<Delivery>() : deliveries;
    }

    /**
     * Sends the emails.
     * @param context the queueable context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer('PW_MagicLinkEmailJob'));
        if (deliveries.isEmpty()) {
            return;
        }
        String subject = PW_Exception.labelOrNull(SUBJECT_LABEL);
        String body = PW_Exception.labelOrNull(BODY_LABEL);
        if (subject == null || body == null) {
            logProblem('Sign-in email labels are missing; no sign-in email was sent', PW_ErrorLog.SEVERITY_ERROR);
            return;
        }
        if (String.isBlank(PW_MagicLinkService.portalBaseUrl())) {
            logProblem(
                'The portal address is unknown, so no sign-in email was sent. Set Portal Address in Portwood Settings.',
                PW_ErrorLog.SEVERITY_ERROR
            );
            return;
        }
        List<Messaging.SingleEmailMessage> messages = buildMessages(subject, body);
        if (!messages.isEmpty() && canSend(messages.size())) {
            send(messages);
        }
    }

    /**
     * Builds one email per delivery whose Contact still has the address the volunteer typed.
     * @param subject the subject text
     * @param bodyTemplate the body text with {0} code, {1} link, {2} minutes
     * @return the messages
     */
    @TestVisible
    private List<Messaging.SingleEmailMessage> buildMessages(String subject, String bodyTemplate) {
        Set<Id> contactIds = new Set<Id>();
        for (Delivery delivery : deliveries) {
            contactIds.add(delivery.contactId);
        }
        Map<Id, Contact> contacts = PW_IdentitySystem.contactsById(contactIds);
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        for (Delivery delivery : deliveries) {
            String address = addressFor(contacts.get(delivery.contactId), delivery.emailDigest);
            if (address == null) {
                continue;
            }
            Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
            message.setToAddresses(new List<String>{ address });
            message.setSaveAsActivity(false);
            message.setUseSignature(false);
            message.setSubject(subject);
            message.setPlainTextBody(
                String.format(
                    bodyTemplate,
                    new List<Object>{
                        delivery.code,
                        PW_MagicLinkService.signInUrl(delivery.linkValue),
                        String.valueOf(PW_MagicLinkService.CHALLENGE_MINUTES)
                    }
                )
            );
            messages.add(message);
        }
        return messages;
    }

    /**
     * The address to send to: the Contact's current address, only when it digests to the address
     * the volunteer typed. A changed address, or a look-alike that matched in the query, gets
     * nothing.
     * @param person the Contact, or null when it was deleted
     * @param emailDigest digest of the normalized address the volunteer typed
     * @return the address, or null
     */
    private static String addressFor(Contact person, String emailDigest) {
        if (person == null || String.isBlank(person.Email)) {
            return null;
        }
        String normalized = PW_Digest.normalizeEmail(person.Email);
        return PW_Digest.constantTimeEquals(PW_Digest.sha256Hex(normalized), emailDigest) ? normalized : null;
    }

    /**
     * Counts the emails against the org's daily cap and reserves them from the org's email
     * allowance.
     * @param count the emails about to be sent
     * @return true when they may be sent
     */
    private static Boolean canSend(Integer count) {
        PW_RateLimiter.Rule daily = new PW_RateLimiter.Rule(DAILY_SEND_KEY, dailyCap(), PW_MagicLinkService.DAY_SECONDS)
            .withCost(count);
        if (!PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ daily }).get(DAILY_SEND_KEY)) {
            logProblem(
                'Sign-In Emails per Day reached; ' + count + ' sign-in email(s) not sent',
                PW_ErrorLog.SEVERITY_WARNING
            );
            return false;
        }
        try {
            Messaging.reserveSingleEmailCapacity(count);
        } catch (System.HandledException error) {
            logProblem(
                'The org daily email allowance is used up; ' + count + ' sign-in email(s) not sent',
                PW_ErrorLog.SEVERITY_WARNING
            );
            return false;
        }
        return true;
    }

    private static Integer dailyCap() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Decimal configured = settings == null ? null : settings.PW_Daily_Link_Emails__c;
        return configured == null || configured < 1 ? DEFAULT_DAILY_EMAILS : configured.intValue();
    }

    @TestVisible
    private static void send(List<Messaging.SingleEmailMessage> messages) {
        Integer failed = 0;
        for (Messaging.SendEmailResult result : Messaging.sendEmail(messages, false)) {
            failed += result.isSuccess() ? 0 : 1;
        }
        if (failed > 0) {
            logProblem(
                failed + ' of ' + messages.size() + ' sign-in email(s) could not be sent',
                PW_ErrorLog.SEVERITY_WARNING
            );
        }
    }

    private static void logProblem(String message, String severity) {
        PW_ErrorLog.log(SOURCE, message, severity);
    }

    /**
     * One sign-in email. Holds the raw code and link value only until the email is sent.
     */
    public inherited sharing class Delivery {
        /** The volunteer's Contact; the email goes to the address on the Contact. */
        public Id contactId { get; private set; }
        /** Digest of the normalized address the volunteer typed. */
        public String emailDigest { get; private set; }
        /** The 6-digit code. */
        public String code { get; private set; }
        /** The one-time link value, put in the sign-in URL's fragment. */
        public String linkValue { get; private set; }
        /**
         * Builds a delivery from a newly issued challenge.
         * @param contactId the volunteer's Contact
         * @param emailDigest digest of the normalized address the volunteer typed
         * @param issued the challenge's raw code and link value
         */
        public Delivery(Id contactId, String emailDigest, PW_LoginChallengeDomain.Issued issued) {
            this.contactId = contactId;
            this.emailDigest = emailDigest;
            this.code = issued.code;
            this.linkValue = issued.linkValue;
        }
    }
}
