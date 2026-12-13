/**
 * The swap emails (PW_Swap_Claimed, PW_Swap_Approved, PW_Swap_Declined), sent through
 * Messaging.sendTemplated after the change commits. The shift time is shown in the org's default
 * time zone.
 */
public inherited sharing class PW_SwapNotices {
    private static final String JOB_NAME = 'PW_SwapNotices.NoticeJob';
    private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    private final String note;

    /**
     * Starts a set of emails.
     * @param note the coordinator's note for the emails, or null
     */
    public PW_SwapNotices(String note) {
        this.note = note;
    }

    /**
     * Adds one email about a swap.
     * @param swap the swap, read with its shift and claimant
     * @param contactId who gets it
     * @param templateKey the email template
     */
    public void add(PW_Shift_Swap__c swap, Id contactId, String templateKey) {
        PW_Shift__c shift = PW_SwapRules.shiftOf(swap);
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.contactId = contactId;
        email.relatedRecordId = swap.Id;
        email.templateKey = templateKey;
        email.mergeValues = new Map<String, String>{
            'shiftName' => shift.Name,
            'shiftStart' => shift.PW_Start__c?.format('EEE, MMM d, h:mm a', timeZone()),
            'claimerName' => swap.PW_Claimant__r?.Name,
            'note' => note ?? ''
        };
        sends.add(email);
    }

    /**
     * Queues the emails to send after the change commits.
     */
    public void enqueue() {
        if (sends.isEmpty()) {
            return;
        }
        NoticeJob job = new NoticeJob(sends);
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(job);
        } else {
            job.execute(null);
        }
    }

    private static String timeZone() {
        String zone = PW_Settings__mdt.getInstance('Default')?.PW_Default_Time_Zone__c;
        return String.isBlank(zone) ? UserInfo.getTimeZone().getID() : zone;
    }

    /**
     * Sends the swap emails after the change commits. A failure is logged to PW_ErrorLog; the
     * swap stands.
     */
    public inherited sharing class NoticeJob implements Queueable {
        private final List<PW_TemplatedSendDto> sends;

        /**
         * Builds the job.
         * @param sends the emails
         */
        public NoticeJob(List<PW_TemplatedSendDto> sends) {
            this.sends = sends;
        }

        /**
         * Sends the emails.
         * @param context the job context, or null when run inline
         */
        public void execute(QueueableContext context) {
            if (context != null) {
                System.attachFinalizer(new PW_JobFinalizer(JOB_NAME));
            }
            try {
                PW_MessagingServices.sends().sendTemplated(sends);
            } catch (Exception error) {
                PW_ErrorLog.log(JOB_NAME, error);
            }
        }
    }
}
