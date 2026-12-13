/**
 * The emails for staff decisions on data requests (PW_DataRequestsDecisions). Each email is kept
 * until the decision is saved, then sent through the Messaging service. An approved copy gets
 * PW_Data_Ready with the way to My data in the portal (the email holds no data), and an approved
 * correction gets PW_Data_Corrected with the way to the profile page: both links need the
 * portal's address, and without one they are not sent and the problem is logged. A declined
 * request gets PW_Data_Request_Declined with the note and the help address.
 */
public with sharing class PW_DataRequestsDecisionEmails {
    /** The email for an approved copy. */
    public static final String TEMPLATE_READY = 'PW_Data_Ready';
    /** The email for an approved correction. */
    public static final String TEMPLATE_CORRECTED = 'PW_Data_Corrected';
    /** The email for a declined request. */
    public static final String TEMPLATE_DECLINED = 'PW_Data_Request_Declined';
    /** The portal route of My data. */
    public static final String MY_DATA_ROUTE = '/#/my-data';
    /** The portal route of the profile page. */
    public static final String PROFILE_ROUTE = '/#/profile';
    private static final String SOURCE = 'PW_DataRequestsDecisionEmails';
    @TestVisible
    private static String portalOverride;

    private final Map<Id, PW_TemplatedSendDto> emailOf = new Map<Id, PW_TemplatedSendDto>();
    // The merge name of each link email's link, by request.
    private final Map<Id, String> linkOf = new Map<Id, String>();
    private final Map<Id, String> routeOf = new Map<Id, String>();

    /**
     * Keeps the email for an approved copy or correction.
     * @param request the request, with its person and kind
     */
    public void addApproved(PW_Data_Request__c request) {
        Boolean copy = request.PW_Request_Type__c == PW_DataRequestsRequestsService.KIND_COPY;
        if (add(request, copy ? TEMPLATE_READY : TEMPLATE_CORRECTED, new Map<String, String>())) {
            linkOf.put(request.Id, copy ? 'myDataLink' : 'profileLink');
            routeOf.put(request.Id, copy ? MY_DATA_ROUTE : PROFILE_ROUTE);
        }
    }

    /**
     * Keeps the email for a declined request.
     * @param request the request, with its person and kind
     * @param note why it was declined
     */
    public void addDeclined(PW_Data_Request__c request, String note) {
        String helpEmail = PW_Settings__mdt.getInstance('Default')?.PW_Support_Email__c;
        add(
            request,
            TEMPLATE_DECLINED,
            new Map<String, String>{
                'requestKind' => request.PW_Request_Type__c,
                'note' => note,
                'helpEmail' => helpEmail == null ? '' : helpEmail
            }
        );
    }

    /**
     * Drops the email of a decision that was not saved.
     * @param requestId the request
     */
    public void drop(Id requestId) {
        emailOf.remove(requestId);
    }

    /**
     * Sends the emails that are kept.
     */
    public void send() {
        if (emailOf.isEmpty()) {
            return;
        }
        String portal = portalAddress();
        List<PW_TemplatedSendDto> emails = new List<PW_TemplatedSendDto>();
        for (Id requestId : emailOf.keySet()) {
            PW_TemplatedSendDto email = emailOf.get(requestId);
            String route = routeOf.get(requestId);
            if (route != null && String.isNotBlank(portal)) {
                email.mergeValues.put(linkOf.get(requestId), portal.removeEnd('/') + route);
            }
            if (route == null || String.isNotBlank(portal)) {
                emails.add(email);
            }
        }
        if (emails.size() < emailOf.size()) {
            PW_ErrorLog.log(
                SOURCE,
                'The portal has no address, so ' +
                    (emailOf.size() - emails.size()) +
                    ' data request emails were not sent',
                PW_ErrorLog.SEVERITY_ERROR
            );
        }
        if (!emails.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(emails);
        }
    }

    // The portal's address, read only when a link email is kept.
    private String portalAddress() {
        if (portalOverride != null) {
            return portalOverride;
        }
        return routeOf.isEmpty() ? null : PW_PortalAddress.baseUrl();
    }

    private Boolean add(PW_Data_Request__c request, String template, Map<String, String> mergeValues) {
        if (request.PW_Contact__c == null) {
            return false;
        }
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.contactId = request.PW_Contact__c;
        email.templateKey = template;
        email.relatedRecordId = request.Id;
        email.mergeValues = mergeValues;
        emailOf.put(request.Id, email);
        return true;
    }
}
