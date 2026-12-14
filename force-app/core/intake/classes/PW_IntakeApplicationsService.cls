/**
 * The Applications part of the Intake service: applications in, the review queue, and decisions.
 *
 * The public Apply page sends submitApplication with no session. The fields are checked, Public
 * Forms per Hour (One Address) is counted, and the form is read; a closed or unknown form is
 * refused. Spam (the honeypot filled, or a form sent sooner than Fastest Human Form after the
 * formStamp getPublicForm issued for it, or with no such stamp) then gets the usual thank-you and
 * saves nothing, after reading the candidates as a real submission does (A41, RT-38). Otherwise the
 * answers are checked, and only then is Applications per Email per Day counted, on the address
 * without its plus part (A41, RT-37), through PW_RateLimiter (digests only); the form, the matching
 * Contacts, and the save go through PW_IntakeApplicationsSystem. Known and unknown emails get the same SubmitResult.
 * A41 (RT-30): both paths link by email only. The public form saves a new Contact past the org's Alert
 * duplicate rules, and answers the usual thank-you when the save fails for any other reason, after
 * rolling back and logging the form and the status code only, so the answer never differs by what
 * the org holds.
 * Staff calls run in user mode: paper applications, the queue, the detail, and decisions (see
 * PW_IntakeApplicationsDecisions). How a Contact is matched is in PW_IntakeApplicationsMatches.
 */
public with sharing class PW_IntakeApplicationsService implements PW_IIntakeApplicationsService {
    /** The portal message after an application is sent. */
    public static final String MESSAGE_RECEIVED = 'apply.received';
    private static final String FORM_CLOSED = 'PW_Error_Int_Form_Closed';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    /** The Source of the entry logged for a public application that could not be saved (A58). */
    public static final String LOST_SOURCE = 'PW_IntakeApplicationsService.submitApplication';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_MIN_SECONDS = 5;
    private static final Integer DEFAULT_PER_EMAIL_PER_DAY = 3;
    private static final Integer DEFAULT_FORMS_PER_HOUR = 30;
    private static final Integer DAY_SECONDS = 86400;
    private static final Integer HOUR_SECONDS = 3600;
    private static final Set<String> KNOWN_STATUSES = new Set<String>{
        'Submitted',
        'In Review',
        'Approved',
        'Waitlisted',
        'Declined'
    };
    private static final Set<String> WAITING = new Set<String>{ 'Submitted', 'In Review' };

    @TestVisible
    private static PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);

    private final PW_IntakeApplicationsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_IntakeApplicationsService() {
        this.selector = new PW_IntakeApplicationsSelector();
    }

    /**
     * Takes a public application. The answer is the same for known and unknown emails and for spam.
     * @param submission the filled-in form
     * @return accepted, with the message to show
     */
    public PW_SubmitResultDto submitApplication(PW_ApplicationSubmissionDto submission) {
        PW_IntakeApplicationsSubmission application = new PW_IntakeApplicationsSubmission(submission);
        // A41 (RT-37): the network is counted first; the email only for a submission that would be
        // saved, so a stranger cannot use up someone's applications with a closed or made-up form.
        count(
            'intake:address:' + PW_SourceNetwork.subject(null),
            setting(settings?.PW_Forms_Per_Hour__c, DEFAULT_FORMS_PER_HOUR),
            HOUR_SECONDS
        );
        PW_Intake_Form__c form = PW_IntakeApplicationsSystem.formBySlug(application.input.formSlug);
        if (form?.PW_Active__c != true) {
            throw PW_Exception.validation(FORM_CLOSED, 'No active form at that address');
        }
        if (application.looksAutomated(form, setting(settings?.PW_Form_Min_Seconds__c, DEFAULT_MIN_SECONDS))) {
            // A41 (RT-38): a caught submission has been counted against the network and has read its
            // form, as a real one has; it also reads the candidates and the waiting check before it
            // answers, so its timing does not tell a bot it was caught. It never counts against the
            // email, which anyone could type (RT-37).
            PW_IntakeApplicationsSystem.candidatesFor(application.person());
            PW_IntakeApplicationsSystem.hasWaiting(null, form.Id);
            return received();
        }
        application.checkAnswers(form);
        count(
            'intake:email:' + emailKey(application.input.email),
            setting(settings?.PW_Applications_Per_Day__c, DEFAULT_PER_EMAIL_PER_DAY),
            DAY_SECONDS
        );
        Savepoint beforeSave = Database.setSavepoint();
        try {
            application.link(PW_IntakeApplicationsSystem.candidatesFor(application.person()), AccessLevel.SYSTEM_MODE);
            PW_IntakeApplicationsSystem.savePublic(application);
        } catch (PW_Exception refusal) {
            throw refusal;
        } catch (Exception failure) {
            Database.rollback(beforeSave);
            // The guest still gets the usual thank-you (RT-30), so this ERROR is where a lost
            // application shows (A58): the form as Context ID, and in the message only the step and
            // the failure's type and status code, never the applicant.
            PW_ErrorLog.Entry lost = new PW_ErrorLog.Entry(
                LOST_SOURCE,
                'Not saved at the ' + application.step + ' step: ' + PW_IntakeApplicationsNewPerson.describe(failure),
                PW_ErrorLog.SEVERITY_ERROR
            );
            lost.contextId = form.Id;
            PW_ErrorLog.log(new List<PW_ErrorLog.Entry>{ lost });
        }
        return received();
    }

    /**
     * Saves a paper application typed in by staff, with the same matching rules as the public form:
     * the match runs in system mode, so a person the staff member cannot open is still found and no
     * second Contact is made. What comes back is read as the user: such a person answers
     * contactHidden with no name, and only Contacts the user can open are listed as duplicates.
     * @param submission the filled-in form
     * @return the saved application with its possible duplicates
     */
    public PW_ApplicationDetailDto submitPaperApplication(PW_ApplicationSubmissionDto submission) {
        if (
            !Schema.SObjectType.PW_Application__c.isCreateable() ||
            !Schema.SObjectType.PW_Application_Answer__c.isCreateable()
        ) {
            throw PW_Exception.notAuthorized('The user cannot add applications');
        }
        PW_IntakeApplicationsSubmission application = new PW_IntakeApplicationsSubmission(submission);
        PW_Intake_Form__c form = selector.formBySlug(application.input.formSlug);
        if (form == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No form at that address');
        }
        application.checkAnswers(form);
        application.link(PW_IntakeApplicationsSystem.candidatesFor(application.person()), AccessLevel.USER_MODE);
        Id applicationId = application.save(new PW_IntakeApplicationsSubmission.UserWriter(), 'Console');
        return paperDetail(applicationId, application);
    }

    /**
     * Applications waiting for a decision, oldest first.
     * @param filter the statuses (none means Submitted and In Review), and an optional form,
     *     program, or chapter
     * @return one row per application
     */
    public List<PW_ApplicationSummaryDto> listReviewQueue(PW_ReviewQueueFilterDto filter) {
        List<String> asked = filter == null ? null : filter.statuses;
        Set<String> wanted = asked == null || asked.isEmpty() ? WAITING : new Set<String>(asked);
        if (!KNOWN_STATUSES.containsAll(wanted)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown application status');
        }
        if (!Schema.SObjectType.PW_Application__c.isAccessible()) {
            throw PW_Exception.notAuthorized('The user cannot read applications');
        }
        return new PW_IntakeApplicationsViews(selector).summaries(selector.queue(wanted, filter));
    }

    /**
     * One application with its answers and possible duplicate Contacts.
     * @param applicationId the application
     * @return the detail
     */
    public PW_ApplicationDetailDto getApplicationDetail(Id applicationId) {
        PW_Application__c application = applicationId?.getSObjectType() == PW_Application__c.SObjectType
            ? selector.withAnswers(applicationId)
            : null;
        if (application == null) {
            throw new PW_Exception('No application ' + applicationId).withLabelKey(NOT_FOUND);
        }
        return new PW_IntakeApplicationsViews(selector).detail(application);
    }

    /**
     * Approves, waitlists, or declines applications.
     * @param decision the applications, the outcome, and the note (needed to decline)
     * @return one result per application, in the order given
     */
    public List<PW_RecordResultDto> decideApplications(PW_ReviewDecisionDto decision) {
        return new PW_IntakeApplicationsDecisions(selector).decide(decision);
    }

    // Staff see the duplicates found from what was typed in, such as a phone not saved on an
    // existing Contact, but only those they can open. One query tells which they can open.
    private PW_ApplicationDetailDto paperDetail(Id applicationId, PW_IntakeApplicationsSubmission application) {
        Set<Id> found = new Set<Id>{ application.applicant.Id };
        for (PW_DuplicateCandidateDto duplicate : application.duplicates) {
            found.add(duplicate.contactId);
        }
        Set<Id> visible = selector.visibleContactIds(found);
        PW_ApplicationDetailDto detail = new PW_IntakeApplicationsViews(selector)
            .detail(selector.withAnswers(applicationId), visible);
        List<PW_DuplicateCandidateDto> shown = new List<PW_DuplicateCandidateDto>();
        for (PW_DuplicateCandidateDto duplicate : application.duplicates) {
            if (visible.contains(duplicate.contactId)) {
                shown.add(duplicate);
            }
        }
        detail.duplicates = shown;
        detail.summary.possibleDuplicates = shown.size();
        return detail;
    }

    private static void count(String key, Integer max, Integer windowSeconds) {
        List<PW_RateLimiter.Rule> rules = new List<PW_RateLimiter.Rule>{
            new PW_RateLimiter.Rule(key, max, windowSeconds)
        };
        if (PW_RateLimiter.tryAcquire(rules).values().contains(false)) {
            throw PW_Exception.rateLimited('Too many applications');
        }
    }

    /**
     * The address the per-email limit counts (A41, RT-37): lower-cased, with any part after a plus
     * sign removed from the local part, so name+1@ and name+2@ share name@'s allowance. Dots are
     * kept, because only some providers ignore them. The saved email stays as typed.
     * @param email the address as typed
     * @return the address to count
     */
    @TestVisible
    private static String emailKey(String email) {
        String address = email.trim().toLowerCase();
        return address.substringBefore('@').substringBefore('+') + '@' + address.substringAfter('@');
    }

    private static Integer setting(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }

    private static PW_SubmitResultDto received() {
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = MESSAGE_RECEIVED;
        return result;
    }
}
