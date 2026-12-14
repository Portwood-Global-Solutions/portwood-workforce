/**
 * Sends the PW_Thank_You emails after a close-out commits (HRS-001), with the link to My hours on
 * the portal. Queued by PW_HoursRosterCloseOut, so finding the portal's address never counts
 * against the close-out's query budget. Runs as the user who queued it, with sharing. A failed
 * send is logged and never touches the hours, which are already saved.
 */
public with sharing class PW_HoursThankYouJob implements Queueable {
    private static final String LOG_SOURCE = 'PW_HoursThankYouJob';
    private static final String HOURS_PATH = '/#/hours';
    private final List<PW_TemplatedSendDto> sends;
    private final Id shiftId;

    /**
     * Builds the job for one shift's thank-yous.
     * @param sends the emails, one for each person who came
     * @param shiftId the shift that was closed out, for the error log
     */
    public PW_HoursThankYouJob(List<PW_TemplatedSendDto> sends, Id shiftId) {
        this.sends = sends;
        this.shiftId = shiftId;
    }

    /**
     * Adds the My hours link to each email and hands them to Messaging.sendTemplated.
     * @param context the platform's job context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer(LOG_SOURCE));
        String link = hoursLink(PW_PortalAddress.baseUrl());
        for (PW_TemplatedSendDto send : sends) {
            send.mergeValues.put('hoursLink', link);
        }
        try {
            PW_MessagingServices.sends().sendTemplated(sends);
        } catch (Exception error) {
            PW_ErrorLog.log(LOG_SOURCE, error, shiftId);
        }
    }

    /**
     * The portal's My hours page, or blank when the org has no portal address.
     * @param base the portal's address
     * @return the link
     */
    @TestVisible
    private static String hoursLink(String base) {
        return String.isBlank(base) ? '' : base.removeEnd('/') + HOURS_PATH;
    }
}
