/**
 * Sends magic-link sign-in emails after the request that created the challenge has saved.
 * `PW_MagicLinkService.requestLink` queues one job per request, for known and unknown addresses
 * alike, so both take the same time; the job for an unknown address has nothing to send.
 *
 * The subject and body come from custom labels `PW_Email_Magic_Link_Subject` and
 * `PW_Email_Magic_Link_Body` (body placeholders: {0} code, {1} sign-in link, {2} minutes valid).
 * If a label is missing, nothing is sent and the problem is logged.
 */
public inherited sharing class PW_MagicLinkEmailJob implements Queueable {
    /** Label with the email subject. */
    public static final String SUBJECT_LABEL = 'PW_Email_Magic_Link_Subject';
    /** Label with the email body. */
    public static final String BODY_LABEL = 'PW_Email_Magic_Link_Body';

    private final List<Delivery> deliveries;
    /** The subject label this job reads; a test points it at a missing label to prove the fallback. */
    @TestVisible
    private String subjectLabel = SUBJECT_LABEL;
    /** The body label this job reads. */
    @TestVisible
    private String bodyLabel = BODY_LABEL;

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
        String subject = PW_Exception.labelOrNull(subjectLabel);
        String body = PW_Exception.labelOrNull(bodyLabel);
        if (subject == null || body == null) {
            PW_ErrorLog.log(
                'PW_MagicLinkEmailJob.execute',
                'Sign-in email labels are missing; no sign-in email was sent',
                PW_ErrorLog.SEVERITY_ERROR
            );
            return;
        }
        Messaging.sendEmail(buildMessages(subject, body));
    }

    /**
     * Builds one email per delivery.
     * @param subject the subject text
     * @param bodyTemplate the body text with {0} code, {1} link, {2} minutes
     * @return the messages
     */
    @TestVisible
    private List<Messaging.SingleEmailMessage> buildMessages(String subject, String bodyTemplate) {
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        for (Delivery delivery : deliveries) {
            Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
            message.setTargetObjectId(delivery.contactId);
            message.setTreatTargetObjectAsRecipient(true);
            message.setSaveAsActivity(false);
            message.setSubject(subject);
            message.setPlainTextBody(
                String.format(
                    bodyTemplate,
                    new List<Object>{
                        delivery.code,
                        delivery.signInUrl,
                        String.valueOf(PW_MagicLinkService.CHALLENGE_MINUTES)
                    }
                )
            );
            messages.add(message);
        }
        return messages;
    }

    /**
     * One sign-in email.
     */
    public inherited sharing class Delivery {
        /** The volunteer's Contact; the email goes to the address on the Contact. */
        public Id contactId { get; private set; }
        /** The 6-digit code. */
        public String code { get; private set; }
        /** The sign-in URL with the link value in its fragment. */
        public String signInUrl { get; private set; }
        /**
         * Builds a delivery.
         * @param contactId the volunteer's Contact
         * @param code the 6-digit code
         * @param signInUrl the sign-in URL
         */
        public Delivery(Id contactId, String code, String signInUrl) {
            this.contactId = contactId;
            this.code = code;
            this.signInUrl = signInUrl;
        }
    }
}
