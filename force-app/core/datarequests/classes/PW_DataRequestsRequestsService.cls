/**
 * The Requests part of the DataRequests service: a volunteer's own data requests and data download
 * from the portal, the data request list and decisions for staff, and anonymizing.
 *
 * Portal operations check the resolved identity's self scope before any query, then read and
 * write through PW_DataRequestsRequestsSystem and PW_DataRequestsMyDataSystem for that identity's
 * Contact only; they take no record Id. Staff operations check access with describe calls first:
 * the list needs read access to Data Requests, and deciding or anonymizing needs edit access
 * (coordinators and admins). The list and the requests to decide are read in user mode through
 * PW_DataRequestsRequestsSelector; decisions are saved and people anonymized through the system
 * classes, because Data Requests are never shared and no one has edit access to Portal Sessions.
 */
public with sharing class PW_DataRequestsRequestsService implements PW_IDataRequestsRequestsService {
    /** The most records one bulk call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** A request for a copy of the person's data. */
    public static final String KIND_COPY = 'Copy of My Data';
    /** A request to fix the person's details. */
    public static final String KIND_CORRECT = 'Correct My Data';
    /** A request to delete the person's data. */
    public static final String KIND_DELETE = 'Delete My Data';
    /** The kinds of data request. */
    public static final Set<String> KINDS = new Set<String>{ KIND_COPY, KIND_CORRECT, KIND_DELETE };
    /** Every data request status. */
    public static final Set<String> ALL_STATUSES = new Set<String>{
        'Received',
        'Verifying',
        'In Progress',
        'Completed',
        'Declined'
    };
    /** The statuses of a request that is finished. */
    public static final Set<String> CLOSED_STATUSES = new Set<String>{ 'Completed', 'Declined' };
    /** The label for an open request of the same kind. */
    public static final String LABEL_ALREADY_REQUESTED = 'PW_Error_Drq_Already_Requested';
    /** The label for a correction request that does not say what to fix. */
    public static final String LABEL_DETAILS_NEEDED = 'PW_Error_Drq_Details_Needed';
    /** The label for signed waivers kept while the rest was anonymized. */
    public static final String LABEL_WAIVER_HOLD = 'PW_Error_Drq_Waiver_Hold';
    /** The label for a record that is gone or hidden. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** The portal message after a request is filed. */
    public static final String MESSAGE_RECEIVED = 'myData.request.received';
    /** The email a person gets when their request is filed. */
    public static final String TEMPLATE_RECEIVED = 'PW_Data_Request_Received';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final Integer MAX_DETAILS = 1000;

    private final PW_DataRequestsRequestsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_DataRequestsRequestsService() {
        this.selector = new PW_DataRequestsRequestsSelector();
    }

    /**
     * The signed-in volunteer asks for a copy of their data, a correction, or deletion. The
     * request is Received, due in 30 days, and the person is emailed.
     * @param identity the resolved portal identity; it must have the self scope
     * @param request the kind, and for a correction what is wrong
     * @return accepted, with the message to show
     */
    public PW_SubmitResultDto requestMyDataAction(PW_Identity identity, PW_DataRequestInputDto request) {
        requireSelf(identity);
        String kind = request?.kind;
        String details = String.isBlank(request?.details) ? null : request.details.trim();
        if (!KINDS.contains(kind) || (details != null && details.length() > MAX_DETAILS)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The data request failed a check');
        }
        if (kind == KIND_CORRECT && details == null) {
            throw PW_Exception.validation(LABEL_DETAILS_NEEDED, 'A correction needs details');
        }
        PW_Data_Request__c filed = PW_DataRequestsRequestsSystem.fileRequest(identity.contactId, kind, details);
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.contactId = identity.contactId;
        email.templateKey = TEMPLATE_RECEIVED;
        email.relatedRecordId = filed.Id;
        email.mergeValues = new Map<String, String>{
            'requestKind' => kind,
            'dueDate' => Datetime.newInstance(filed.PW_Due_On__c, Time.newInstance(12, 0, 0, 0)).format('MMMM d, yyyy')
        };
        PW_MessagingServices.sends().sendTemplated(new List<PW_TemplatedSendDto>{ email });
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = MESSAGE_RECEIVED;
        return result;
    }

    /**
     * Everything Portwood holds about the signed-in volunteer, as one JSON document in the
     * answer. Limited per person and address.
     * @param identity the resolved portal identity; it must have the self scope
     * @return the file
     */
    public PW_MyDataFileDto downloadMyData(PW_Identity identity) {
        requireSelf(identity);
        return PW_DataRequestsMyDataSystem.fileFor(identity.contactId);
    }

    /**
     * The data requests with any of the statuses, oldest first.
     * @param statuses the statuses; none means every status
     * @return one view per request the caller can see
     */
    public List<PW_DataRequestViewDto> listDataRequests(List<String> statuses) {
        if (!Schema.SObjectType.PW_Data_Request__c.isAccessible()) {
            throw noAccess();
        }
        Set<String> wanted = statuses == null || statuses.isEmpty() ? ALL_STATUSES : new Set<String>(statuses);
        requireAtMost(statuses == null ? 0 : statuses.size());
        if (!ALL_STATUSES.containsAll(wanted)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown data request status');
        }
        List<PW_DataRequestViewDto> views = new List<PW_DataRequestViewDto>();
        for (PW_Data_Request__c request : selector.requestsWithStatuses(wanted)) {
            PW_DataRequestViewDto view = new PW_DataRequestViewDto();
            view.requestId = request.Id;
            view.contactId = request.PW_Contact__c;
            view.contactName = request.PW_Contact__r?.Name;
            view.kind = request.PW_Request_Type__c;
            view.status = request.PW_Status__c;
            view.details = request.PW_Notes__c;
            view.requestedOn = request.CreatedDate;
            view.dueOn = request.PW_Due_On__c;
            view.completedOn = request.PW_Completed_On__c;
            views.add(view);
        }
        return views;
    }

    /**
     * Approves or declines data requests. Approved deletions anonymize the person.
     * @param decision the requests, Approved or Declined, and a note (needed to decline)
     * @return one result per request, in the order given
     */
    public List<PW_RecordResultDto> decideDataRequests(PW_DataRequestDecisionDto decision) {
        return new PW_DataRequestsDecisions(selector).decide(decision);
    }

    /**
     * Replaces people's personal details with placeholders and revokes their sessions; hours stay.
     * Only people the caller can see are anonymized; the rest answer Not Found.
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given
     */
    public List<PW_AnonymizeResultDto> anonymizeContacts(List<Id> contactIds) {
        List<Id> people = contactIds == null ? new List<Id>() : contactIds;
        requireAtMost(people.size());
        if (!Schema.SObjectType.PW_Data_Request__c.isUpdateable()) {
            throw noAccess();
        }
        List<PW_AnonymizeResultDto> results = new List<PW_AnonymizeResultDto>();
        if (people.isEmpty()) {
            return results;
        }
        Set<Id> visible = new Map<Id, Contact>(selector.visibleContacts(new Set<Id>(people))).keySet();
        Map<Id, PW_AnonymizeResultDto> done = PW_DataRequestsAnonymizeSystem.anonymize(visible);
        for (Id contactId : people) {
            results.add(done.containsKey(contactId) ? done.get(contactId) : notFound(contactId));
        }
        return results;
    }

    /**
     * Refuses a call with more than 200 items.
     * @param count how many were given
     */
    public static void requireAtMost(Integer count) {
        if (count > MAX_ITEMS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than ' + MAX_ITEMS + ' at once');
        }
    }

    private static void requireSelf(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
    }

    private static PW_Exception noAccess() {
        return PW_Exception.notAuthorized('The user has no access to data requests');
    }

    private static PW_AnonymizeResultDto notFound(Id contactId) {
        PW_AnonymizeResultDto result = new PW_AnonymizeResultDto();
        result.contactId = contactId;
        result.anonymized = false;
        result.hoursKept = 0;
        result.sessionsRevoked = 0;
        result.waiversKept = 0;
        result.errorKey = LABEL_NOT_FOUND;
        return result;
    }
}
