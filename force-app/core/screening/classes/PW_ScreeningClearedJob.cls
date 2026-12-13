/**
 * Sends the "Screening cleared" emails (PW_Screening_Cleared) after PW_ScreeningPipelineDecisions
 * has saved the step decisions that finished someone's plan. Each email's findLink opens the
 * portal's shift list. Building it reads PW_PortalAddress.baseUrl (2 queries), so it happens here,
 * after the decisions are saved, and decideSteps keeps its query budget.
 *
 * This is a one-off queued job, not a scheduled one: it has no no-argument constructor, so the job
 * catalog (PW_JobCatalog) leaves it out. When the portal has no address (Portal Address in Portwood
 * Settings, or the active portal site), no email is sent and the problem is logged, because the
 * email's link could not be opened.
 */
public with sharing class PW_ScreeningClearedJob implements Queueable {
    /** The merge value that carries the link to the portal's shift list. */
    public static final String FIND_LINK = 'findLink';
    /** The portal route of the shift list. */
    public static final String SHIFTS_ROUTE = '/#/shifts';
    private static final String SOURCE = 'PW_ScreeningClearedJob';
    @TestVisible
    private static String portalOverride;

    private final List<PW_TemplatedSendDto> emails;

    /**
     * Builds the job.
     * @param emails the Screening Cleared emails, each with its roleName; findLink is added here
     */
    public PW_ScreeningClearedJob(List<PW_TemplatedSendDto> emails) {
        this.emails = emails == null ? new List<PW_TemplatedSendDto>() : emails;
    }

    /**
     * Adds the shift list link to each email and sends them all.
     * @param context the queueable context
     */
    public void execute(QueueableContext context) {
        System.attachFinalizer(new PW_JobFinalizer(SOURCE));
        if (emails.isEmpty()) {
            return;
        }
        String portal = portalOverride == null ? PW_PortalAddress.baseUrl() : portalOverride;
        if (String.isBlank(portal)) {
            String problem =
                'No Screening Cleared email was sent to ' +
                emails.size() +
                ' people: the portal has no address';
            PW_ErrorLog.log(SOURCE, problem, PW_ErrorLog.SEVERITY_ERROR);
            return;
        }
        String findLink = portal.removeEnd('/') + SHIFTS_ROUTE;
        for (PW_TemplatedSendDto email : emails) {
            email.mergeValues.put(FIND_LINK, findLink);
        }
        PW_MessagingServices.sends().sendTemplated(emails);
    }
}
