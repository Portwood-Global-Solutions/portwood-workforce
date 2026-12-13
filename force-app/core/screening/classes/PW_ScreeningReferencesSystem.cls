/**
 * The public reference form's reads and writes for PW_ScreeningReferencesService.
 *
 * Without sharing, in system mode, because the referee opens the form as the portal's site guest
 * user, which has no access to References, Contacts, intake forms, or screening steps of its own
 * (CLAUDE.md, guest-safe endpoints). The reach is kept small instead:
 *
 * - Every call first counts against Public Forms per Hour (One Address) for the caller's network
 *   (`PW_SourceNetwork`), before anything is read.
 * - Every read starts from the SHA-256 digest of the link key and reaches only the one Reference
 *   it matches, compared in constant time. A used, expired, or unknown key gets the same answer.
 * - The form shows only the person's first name, the organization's name, the questions of the
 *   active Reference Check intake form, and the last day the link works.
 * - Sending answers changes only that Reference (and uses its link up) and moves its screening
 *   step from Not Started to In Progress.
 * - For staff, it writes only the link digest of References the staff caller has just saved,
 *   because staff have no access to the digest field.
 */
public without sharing class PW_ScreeningReferencesSystem {
    /** The rate-limit subject prefix; the caller's network follows it. */
    public static final String LIMIT_PREFIX = 'referenceForm:';
    /** Error for a link that was used, has expired, or matches nothing. */
    public static final String LABEL_LINK_USED = 'PW_Error_Scr_Link_Used';
    /** The thank-you message the form shows after the answers are stored. */
    public static final String MESSAGE_THANKS = 'referenceForm.thanks';
    /** The intake form purpose that holds the reference questions. */
    public static final String PURPOSE = 'Reference Check';
    private static final String SETTINGS_RECORD = 'Default';
    private static final String STATUS_RECEIVED = 'Received';
    private static final String STEP_NOT_STARTED = 'Not Started';
    private static final String STEP_IN_PROGRESS = 'In Progress';
    private static final Integer DEFAULT_LINK_DAYS = 14;
    private static final Integer DEFAULT_FORMS_PER_HOUR = 30;
    private static final Integer HOUR_SECONDS = 3600;

    /**
     * Opens the form behind a link. Opening it does not use the link up.
     * @param referenceKey the key from the link
     * @return the form
     * @throws PW_Exception.RateLimitedException past the limit for the caller's network
     * @throws PW_Exception.ValidationException with PW_Error_Scr_Link_Used for a used, expired, or
     *     unknown key
     */
    public static PW_ReferenceFormViewDto form(String referenceKey) {
        countTry();
        PW_Reference__c reference = usableReference(referenceKey);
        PW_ReferenceFormViewDto view = new PW_ReferenceFormViewDto();
        view.volunteerFirstName = reference.PW_Contact__r?.FirstName;
        view.organizationName = organizationName();
        view.expiresOn = reference.PW_Link_Expires_At__c.date();
        view.questions = new List<PW_FormQuestionViewDto>();
        for (PW_Form_Question__c question : referenceQuestions()) {
            view.questions.add(PW_ScreeningReferenceAnswers.toView(question));
        }
        return view;
    }

    /**
     * Stores a referee's answers on the Reference the key matches and uses the link up.
     * @param response the key, the referee's name, and the answers
     * @return accepted, with the thank-you message key
     * @throws PW_Exception.RateLimitedException past the limit for the caller's network
     * @throws PW_Exception.ValidationException with PW_Error_Scr_Link_Used for a used, expired, or
     *     unknown key, or PW_Error_Validation when an answer is missing or does not fit the form
     */
    public static PW_SubmitResultDto submit(PW_ReferenceResponseDto response) {
        countTry();
        PW_Reference__c reference = usableReference(response?.referenceKey);
        PW_ScreeningReferenceAnswers answers = new PW_ScreeningReferenceAnswers(referenceQuestions(), response);
        // The digest goes too, so the used key matches nothing at all.
        Database.update(
            new PW_Reference__c(
                Id = reference.Id,
                PW_Status__c = STATUS_RECEIVED,
                PW_Received_On__c = Datetime.now(),
                PW_Referee_Name__c = answers.refereeName,
                PW_Response__c = answers.text,
                PW_Recommends__c = answers.recommends,
                PW_Form_Link_Digest__c = null
            ),
            AccessLevel.SYSTEM_MODE
        );
        if (reference.PW_Volunteer_Screening__r?.PW_Status__c == STEP_NOT_STARTED) {
            Database.update(
                new PW_Volunteer_Screening__c(
                    Id = reference.PW_Volunteer_Screening__c,
                    PW_Status__c = STEP_IN_PROGRESS
                ),
                AccessLevel.SYSTEM_MODE
            );
        }
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = MESSAGE_THANKS;
        return result;
    }

    /**
     * Keeps the link digests of References the staff caller has just saved. Staff have no access to
     * the digest field, so that no one can read or copy a link's fingerprint; only this write sets it.
     * @param digestByReference the SHA-256 digest of each new Reference's link key, by Reference Id
     */
    public static void keepLinkDigests(Map<Id, String> digestByReference) {
        List<PW_Reference__c> references = new List<PW_Reference__c>();
        for (Id referenceId : digestByReference.keySet()) {
            references.add(
                new PW_Reference__c(Id = referenceId, PW_Form_Link_Digest__c = digestByReference.get(referenceId))
            );
        }
        if (!references.isEmpty()) {
            Database.update(references, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * How long a reference link works: Reference Link Lifetime (Days) in Portwood Settings, or 14.
     * @return the days
     */
    public static Integer linkDays() {
        return positiveOr(settings()?.PW_Reference_Link_Days__c, DEFAULT_LINK_DAYS);
    }

    /**
     * The organization's name for the form and the emails: Organization Name in Portwood Settings,
     * or the Salesforce org's name.
     * @return the name
     */
    public static String organizationName() {
        String configured = settings()?.PW_Org_Display_Name__c;
        return String.isBlank(configured) ? UserInfo.getOrganizationName() : configured;
    }

    private static void countTry() {
        Integer perHour = positiveOr(settings()?.PW_Forms_Per_Hour__c, DEFAULT_FORMS_PER_HOUR);
        PW_RateLimiter.check(LIMIT_PREFIX + PW_SourceNetwork.subject(null), perHour, HOUR_SECONDS);
    }

    // Every key, well formed or not, costs the same lookup, so a used, expired, or unknown key
    // cannot be told apart by its answer or its timing. The row is locked, so two answers sent at
    // once cannot both use the same link.
    private static PW_Reference__c usableReference(String referenceKey) {
        String digest = PW_Digest.sha256Hex(referenceKey);
        List<PW_Reference__c> found = [
            SELECT
                Id,
                PW_Status__c,
                PW_Link_Expires_At__c,
                PW_Form_Link_Digest__c,
                PW_Contact__r.FirstName,
                PW_Volunteer_Screening__c,
                PW_Volunteer_Screening__r.PW_Status__c
            FROM PW_Reference__c
            WHERE PW_Form_Link_Digest__c = :digest
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        PW_Reference__c reference = found.isEmpty() ? new PW_Reference__c() : found[0];
        Boolean usable =
            PW_Digest.isUrlValue(referenceKey) &&
            PW_Digest.constantTimeEquals(digest, reference.PW_Form_Link_Digest__c) &&
            reference.PW_Status__c == PW_ScreeningReferencesService.STATUS_REQUESTED &&
            reference.PW_Link_Expires_At__c > Datetime.now();
        if (!usable) {
            throw PW_Exception.validation(LABEL_LINK_USED, 'This reference link cannot be used');
        }
        return reference;
    }

    private static List<PW_Form_Question__c> referenceQuestions() {
        List<PW_Intake_Form__c> forms = [
            SELECT
                Id,
                (
                    SELECT
                        Id,
                        PW_Question_Text__c,
                        PW_Hint__c,
                        PW_Answer_Type__c,
                        PW_Options__c,
                        PW_Required__c,
                        PW_Order__c,
                        PW_Maps_To_Field__c
                    FROM PW_Questions__r
                    ORDER BY PW_Order__c, Name
                    LIMIT :PW_ScreeningReferenceAnswers.MAX_ANSWERS
                )
            FROM PW_Intake_Form__c
            WHERE PW_Purpose__c = :PURPOSE AND PW_Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
        return forms.isEmpty() ? new List<PW_Form_Question__c>() : forms[0].PW_Questions__r;
    }

    private static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    private static Integer positiveOr(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }
}
