/**
 * The References part of the Screening service (SCR-002): staff ask referees for a reference, and
 * referees answer on a public form behind a single-use link.
 *
 * `requestReferences` saves the References as the staff caller, in user mode. Each link key is 32
 * random bytes; the Reference keeps only its SHA-256 digest, which staff can neither read nor set,
 * so `PW_ScreeningReferencesSystem` writes it onto the References just saved. The key itself goes
 * only into the emailed link, after "#" in the portal address, so it never reaches a server log. The emails go from a queued job after
 * the References save (`PW_ScreeningReferenceEmails`), because finding the portal's address costs
 * queries this call's budget does not have; the keys live only in that job.
 *
 * `getReferenceForm` and `submitReference` are public: the site guest user who opens the form can
 * read nothing of its own, so they go through `PW_ScreeningReferencesSystem`, which reaches only the
 * one Reference whose digest matches the key.
 */
public with sharing class PW_ScreeningReferencesService implements PW_IScreeningReferencesService {
    /** The most reference requests in one call. */
    public static final Integer MAX_ITEMS = 200;
    /** A Reference waiting for its referee. */
    public static final String STATUS_REQUESTED = 'Requested';
    /** Error for a person the caller cannot see. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final Pattern EMAIL_FORMAT = Pattern.compile('[^@\\s]+@[^@\\s]+\\.[^@\\s]+');
    private static final Integer MAX_NAME = 120;
    private static final Integer MAX_EMAIL = 80;

    private final PW_ScreeningReferencesSelector selector;

    /** Builds the service. Touches no data. */
    public PW_ScreeningReferencesService() {
        this.selector = new PW_ScreeningReferencesSelector();
    }

    /**
     * Saves a Reference with a fresh single-use link for each request and queues the emails. The
     * whole call is refused when any request is malformed; a person the caller cannot see fails
     * only that row, with PW_Error_Not_Found.
     * @param requests who to ask, about whom; at most 200
     * @return one result per request, in order
     */
    public List<PW_RecordResultDto> requestReferences(List<PW_ReferenceRequestDto> requests) {
        List<PW_ReferenceRequestDto> asked = requests == null ? new List<PW_ReferenceRequestDto>() : requests;
        requireValid(asked);
        if (asked.isEmpty()) {
            return new List<PW_RecordResultDto>();
        }
        Map<Id, Contact> people = selector.peopleWithReferenceSteps(contactIdsOf(asked));
        Datetime expiresAt = Datetime.now().addDays(PW_ScreeningReferencesSystem.linkDays());
        PW_ScreeningReferenceEmails emails = new PW_ScreeningReferenceEmails(expiresAt);
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        List<PW_RecordResultDto> saving = new List<PW_RecordResultDto>();
        List<PW_Reference__c> references = new List<PW_Reference__c>();
        List<String> keys = new List<String>();
        for (PW_ReferenceRequestDto request : asked) {
            PW_RecordResultDto result = failed(LABEL_NOT_FOUND);
            results.add(result);
            Contact person = people.get(request.contactId);
            if (person != null) {
                String key = PW_Digest.randomUrlValue();
                saving.add(result);
                keys.add(key);
                PW_Reference__c reference = referenceFor(request, person);
                reference.PW_Link_Expires_At__c = expiresAt;
                references.add(reference);
            }
        }
        List<Database.SaveResult> saved = Database.insert(references, false, AccessLevel.USER_MODE);
        for (Integer i = 0; i < saved.size(); i++) {
            if (saved[i].isSuccess()) {
                succeeded(saving[i], saved[i].getId());
                emails.add(references[i], people.get(references[i].PW_Contact__c).Name, keys[i]);
            } else {
                saving[i].errorKey = PW_Exception.LABEL_VALIDATION;
            }
        }
        PW_ScreeningReferencesSystem.keepLinkDigests(emails.digests());
        emails.enqueue();
        return results;
    }

    /**
     * Opens the public reference form behind a single-use link. Opening it does not use the link up.
     * @param referenceKey the key from the emailed link
     * @return the volunteer's first name, the organization's name, the questions, and the last day
     *     the link works
     */
    public PW_ReferenceFormViewDto getReferenceForm(String referenceKey) {
        return PW_ScreeningReferencesSystem.form(referenceKey);
    }

    /**
     * Stores a referee's answers and uses the link up.
     * @param response the key, the referee's name, and the answers
     * @return accepted, with the thank-you message key
     */
    public PW_SubmitResultDto submitReference(PW_ReferenceResponseDto response) {
        return PW_ScreeningReferencesSystem.submit(response);
    }

    private static void requireValid(List<PW_ReferenceRequestDto> asked) {
        if (asked.size() > MAX_ITEMS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'At most ' + MAX_ITEMS + ' reference requests at once');
        }
        for (PW_ReferenceRequestDto request : asked) {
            requireRequest(isRequest(request));
        }
        if (!Schema.SObjectType.PW_Reference__c.isCreateable()) {
            throw PW_Exception.notAuthorized('The caller cannot ask for references');
        }
    }

    private static void requireRequest(Boolean valid) {
        if (!valid) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'Each reference request needs a person, a referee name, and an email address'
            );
        }
    }

    private static Boolean isRequest(PW_ReferenceRequestDto request) {
        return request != null &&
            request.contactId != null &&
            isText(request.refereeName, MAX_NAME) &&
            isText(request.refereeEmail, MAX_EMAIL) &&
            EMAIL_FORMAT.matcher(request.refereeEmail.trim()).matches();
    }

    private static Boolean isText(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.trim().length() <= maxLength;
    }

    private static Set<Id> contactIdsOf(List<PW_ReferenceRequestDto> asked) {
        Set<Id> contactIds = new Set<Id>();
        for (PW_ReferenceRequestDto request : asked) {
            contactIds.add(request.contactId);
        }
        return contactIds;
    }

    private static void succeeded(PW_RecordResultDto result, Id recordId) {
        result.recordId = recordId;
        result.success = true;
        result.errorKey = null;
    }

    private static PW_RecordResultDto failed(String errorKey) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.success = false;
        result.errorKey = errorKey;
        return result;
    }

    private static PW_Reference__c referenceFor(PW_ReferenceRequestDto request, Contact person) {
        List<PW_Volunteer_Screening__c> steps = person.PW_Screening_Progress__r;
        return new PW_Reference__c(
            PW_Contact__c = person.Id,
            PW_Volunteer_Screening__c = steps.isEmpty() ? null : steps[0].Id,
            PW_Referee_Name__c = request.refereeName.trim(),
            PW_Referee_Email__c = request.refereeEmail.trim(),
            PW_Status__c = STATUS_REQUESTED,
            PW_Requested_On__c = Datetime.now()
        );
    }
}
