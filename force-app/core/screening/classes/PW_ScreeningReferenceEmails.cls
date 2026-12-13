/**
 * Sends the "Reference request" emails (PW_Reference_Request) for References that have just been
 * saved, as a queued job, so the request call stays within its query budget. Each email goes to the
 * referee's address, not a Contact, with a link to the portal's reference form that carries the
 * single-use key after "#". The keys live only in this job; the References keep only their digests.
 *
 * When the portal has no address (Portal Address in Portwood Settings, or the active portal site),
 * no email is sent and the problem is logged, because a link without an address cannot be opened.
 */
public with sharing class PW_ScreeningReferenceEmails implements Queueable {
    /** The template for the request email. */
    public static final String TEMPLATE_REQUEST = 'PW_Reference_Request';
    /** The portal route of the reference form; the key follows it. */
    public static final String FORM_PATH = '/#/reference/';
    /** The merge value that carries the link. */
    public static final String FORM_LINK = 'formLink';
    private static final String SOURCE = 'PW_ScreeningReferenceEmails';
    @TestVisible
    private static String portalOverride;
    private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    private final List<String> keys = new List<String>();
    private final String expiresOn;
    private final String organizationName;

    /**
     * Starts an empty batch of emails.
     * @param expiresAt when the links stop working
     */
    public PW_ScreeningReferenceEmails(Datetime expiresAt) {
        this.expiresOn = expiresAt.format('MMMM d, yyyy');
        this.organizationName = PW_ScreeningReferencesSystem.organizationName();
    }

    /**
     * Adds the email for one saved Reference.
     * @param reference the saved Reference
     * @param volunteerName the name of the person the reference is about
     * @param key the link key whose digest the Reference keeps
     */
    public void add(PW_Reference__c reference, String volunteerName, String key) {
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.templateKey = TEMPLATE_REQUEST;
        email.emailAddress = reference.PW_Referee_Email__c;
        email.relatedRecordId = reference.Id;
        email.mergeValues = new Map<String, String>{
            'refereeName' => reference.PW_Referee_Name__c,
            'volunteerName' => volunteerName,
            'organizationName' => organizationName,
            'expiresOn' => expiresOn
        };
        sends.add(email);
        keys.add(key);
    }

    /**
     * The SHA-256 digest of each added Reference's link key, for the References to keep.
     * @return the digests, by Reference Id
     */
    public Map<Id, String> digests() {
        Map<Id, String> digestByReference = new Map<Id, String>();
        for (Integer i = 0; i < sends.size(); i++) {
            digestByReference.put(sends[i].relatedRecordId, PW_Digest.sha256Hex(keys[i]));
        }
        return digestByReference;
    }

    /** Queues the job when there is anything to send. */
    public void enqueue() {
        if (!sends.isEmpty()) {
            System.enqueueJob(this);
        }
    }

    /**
     * Puts each link in its email and sends them all.
     * @param context the queueable context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer(SOURCE));
        String base = portalOverride != null ? portalOverride : PW_PortalAddress.baseUrl();
        if (String.isBlank(base)) {
            PW_ErrorLog.log(
                SOURCE,
                'The portal has no address, so ' + sends.size() + ' reference request emails were not sent',
                PW_ErrorLog.SEVERITY_ERROR
            );
            return;
        }
        for (Integer i = 0; i < sends.size(); i++) {
            sends[i].mergeValues.put(FORM_LINK, base.removeEnd('/') + FORM_PATH + keys[i]);
        }
        PW_MessagingServices.sends().sendTemplated(sends);
    }
}
