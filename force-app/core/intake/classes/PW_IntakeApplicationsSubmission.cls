/**
 * One filled-in form on its way in: checks the fields and answers against the contract and the
 * form, then saves the applicant (when new), the application, its files, and its answers, and
 * one outbox row (PW_OutboxEvents, Kind Application Submitted) that the Automated Process user
 * publishes as PW_Application_Submitted__e; nothing publishes in the person's transaction (A39).
 *
 * A new Contact starts with Volunteer Status Applicant, and its mapped answers fill its Contact
 * fields. An existing Contact is never changed by an application, so no one can rewrite another
 * person's details by typing their email. A Multi-Select answer is its choices joined by ; with no
 * spaces (A22) and is saved that way. The application itself is saved through
 * PW_IntakeApplicationsSystem, because Matched an Existing Person and Possible Duplicate are set by
 * Portwood code and no one may edit them.
 */
public inherited sharing class PW_IntakeApplicationsSubmission {
    /** The most answers one application carries. */
    public static final Integer MAX_ANSWERS = 100;
    private static final String REQUIRED_ANSWER = 'PW_Error_Int_Required_Answer';
    private static final Pattern EMAIL = Pattern.compile('^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$');
    private static final Integer MAX_TEXT = 32768;
    private static final Integer MAX_FILE_NAME = 255;
    private static final Integer MAX_FILE_BASE64 = 2796204;
    private static final Integer MAX_QUESTION_TEXT = 255;
    /** The Question Text of the answer that keeps what a known applicant typed (A41, RT-34). */
    public static final String AS_SENT = 'As sent';

    /** What was sent. */
    public final PW_ApplicationSubmissionDto input;
    /** The form, set by checkAnswers. */
    public PW_Intake_Form__c form { get; private set; }
    /** The Contact the application is for, set by link. */
    public Contact applicant { get; private set; }
    /** True when the email matched a Contact already in the org (A22). */
    public Boolean matchedExisting { get; private set; }
    /** Other Contacts that may be the same person, set by link. */
    public List<PW_DuplicateCandidateDto> duplicates { get; private set; }
    /**
     * True when the application is flagged Possible Duplicate for a reason beyond its duplicates:
     * one of the org's duplicate rules matched the new Contact (A41, RT-30), or the person already
     * has an application waiting on this form (A41, RT-37).
     */
    public Boolean flagged { get; private set; }
    private final Map<Id, PW_Form_Question__c> questionById = new Map<Id, PW_Form_Question__c>();
    // How this application is saved: SYSTEM_MODE for the public form, USER_MODE for staff.
    private AccessLevel mode = AccessLevel.USER_MODE;

    /**
     * Checks the fields the contract limits; the answers wait for the form.
     * @param input the submission
     */
    public PW_IntakeApplicationsSubmission(PW_ApplicationSubmissionDto input) {
        Boolean named = input != null && fits(input.firstName, 40) && fits(input.lastName, 80);
        Boolean reachable = named && fits(input.email, 80) && EMAIL.matcher(input.email.trim()).matches();
        Boolean shaped =
            reachable &&
            fits(input.formSlug, 60) &&
            (input.phone == null ||
            input.phone.length() <= 40) &&
            (input.honeypot == null ||
            input.honeypot.length() <= 255) &&
            input.startedAt != null &&
            input.answers != null &&
            input.answers.size() <= MAX_ANSWERS;
        refuseUnless(shaped, 'The application failed a check');
        this.input = input;
    }

    /**
     * True for a submission a person did not send: the honeypot is filled, or it came sooner than
     * the fastest a person fills a form. A41 (RT-38): the time is the one in formStamp, which
     * getPublicForm issued for this form; startedAt is not used. A missing, altered, other-form, or
     * day-old stamp counts as automated.
     * @param form the form the submission is for
     * @param minSeconds Fastest Human Form (Seconds)
     * @return whether to answer as usual and save nothing
     */
    public Boolean looksAutomated(PW_Intake_Form__c form, Integer minSeconds) {
        Datetime issued = PW_IntakeFormStamp.issuedAt(input.formStamp, form.Id);
        return String.isNotBlank(input.honeypot) || issued == null || issued.addSeconds(minSeconds) > Datetime.now();
    }

    /**
     * Checks every answer against the form: each question is on the form once, each required
     * question has an answer, and each answer fits its type.
     * @param form the form with its questions
     */
    public void checkAnswers(PW_Intake_Form__c form) {
        this.form = form;
        questionById.putAll(form.PW_Questions__r);
        Set<Id> seen = new Set<Id>();
        Set<Id> answered = new Set<Id>();
        for (PW_AnswerInputDto answer : input.answers) {
            PW_Form_Question__c question = answer == null ? null : questionById.get(answer.questionId);
            refuseUnless(question != null && seen.add(question.Id), 'An answer is not for this form');
            refuseUnless(PW_IntakeApplicationsAnswers.fits(question, answer), 'An answer does not fit its question');
            if (PW_IntakeApplicationsAnswers.answers(question, answer)) {
                answered.add(question.Id);
            }
        }
        for (PW_Form_Question__c question : form.PW_Questions__r) {
            if (question.PW_Required__c && !answered.contains(question.Id)) {
                throw PW_Exception.validation(REQUIRED_ANSWER, 'A required question has no answer');
            }
        }
    }

    /**
     * Who this is, as a Contact that is not saved: the name, email, and phone sent.
     * @return the person
     */
    public Contact person() {
        return new Contact(
            FirstName = input.firstName.trim(),
            LastName = input.lastName.trim(),
            Email = input.email.trim(),
            Phone = String.isBlank(input.phone) ? null : input.phone.trim()
        );
    }

    /**
     * Links the application to the existing Contact with the same email, or a new one, and finds
     * possible duplicates. A41: the same name and phone only flag Possible Duplicate, on the public
     * form and on paper, so no one can attach an application to someone else's Contact.
     * @param candidates Contacts read for this person, the email match first, then oldest first
     * @param mode USER_MODE to fill only Contact fields the running user may create
     */
    public void link(List<Contact> candidates, AccessLevel mode) {
        this.mode = mode;
        Contact sent = person();
        Contact existing = PW_IntakeApplicationsMatches.existingByEmail(sent, candidates);
        // A41 (RT-37): one query for every applicant, known or not, so the work stays the same.
        flagged = PW_IntakeApplicationsSystem.hasWaiting(existing?.Id, form.Id);
        matchedExisting = PW_IntakeApplicationsMatches.matchedByEmail(sent, existing);
        applicant = existing == null ? newContact(sent, new PW_IntakeApplicationsAnswers(mode)) : existing;
        Contact compared = sent.clone(false);
        compared.Id = applicant.Id;
        duplicates = PW_IntakeApplicationsMatches.duplicatesOf(compared, candidates);
    }

    /**
     * Saves the application and everything with it.
     * @param writer the user-mode writer for staff, the system writer for the public form
     * @param source Portal or Console
     * @return the application's Id
     */
    public Id save(Writer writer, String source) {
        if (applicant.Id == null) {
            savePerson(writer);
        }
        PW_Application__c application = new PW_Application__c(
            PW_Contact__c = applicant.Id,
            PW_Intake_Form__c = form.Id,
            PW_Program__c = form.PW_Program__c,
            PW_Chapter__c = form.PW_Chapter__c,
            PW_Status__c = 'Submitted',
            PW_Source__c = source,
            PW_Submitted_On__c = Datetime.now(),
            PW_Matched_Existing__c = matchedExisting,
            PW_Possible_Duplicate__c = flagged || !duplicates.isEmpty()
        );
        PW_IntakeApplicationsSystem.insertApplication(application);
        // A41 (RT-34): where an unknown applicant's Contact is inserted, a known one's typed name and
        // phone are kept in their own insert, so both cost the same work; the Contact keeps its own.
        writer.keepAsSent(application, input);
        Map<Id, Id> documentByQuestion = saveFiles(application.Id, writer);
        List<PW_Application_Answer__c> answers = new List<PW_Application_Answer__c>();
        for (PW_AnswerInputDto answer : input.answers) {
            if (!PW_IntakeApplicationsAnswers.isBlank(answer)) {
                answers.add(toRecord(answer, application.Id, documentByQuestion.get(answer.questionId)));
            }
        }
        writer.insertAll(answers);
        // No person may publish Application Submitted (A39, RT-21): the outbox row is published by
        // the Automated Process user from the outbox's change-event trigger.
        PW_OutboxEvents.queue(
            PW_OutboxEvents.APPLICATION_SUBMITTED,
            application.Id,
            new Map<String, Object>{ PW_OutboxEvents.PERSON_ID => applicant.Id, PW_OutboxEvents.FORM_ID => form.Id }
        );
        return application.Id;
    }

    // Saves the new Contact past Alert duplicate rules. When a Block rule refuses it, the
    // application goes to the oldest Contact the rule matched, flagged, and that Contact is never
    // changed; any other failure stops the save with its status code only.
    private void savePerson(Writer writer) {
        PW_IntakeApplicationsNewPerson.Result saved = writer.insertPerson(applicant);
        // A new person has no waiting application, so only the rules decide the flag here.
        flagged = saved.duplicate;
        if (!saved.saved) {
            applicant = new Contact(Id = PW_IntakeApplicationsNewPerson.blockedMatch(saved));
            matchedExisting = false;
        }
    }

    // A41 (RT-31): Portwood names a saved file from the question and the application number, with
    // the extension of the type found in its first bytes; the uploaded name is never used.
    private Map<Id, Id> saveFiles(Id applicationId, Writer writer) {
        Map<Id, ContentVersion> fileByQuestion = new Map<Id, ContentVersion>();
        Map<Id, Id> documentByQuestion = new Map<Id, Id>();
        String applicationNumber;
        for (PW_AnswerInputDto answer : input.answers) {
            if (answer.file == null) {
                continue;
            }
            applicationNumber = applicationNumber ?? numberOf(applicationId);
            String title = (questionById.get(answer.questionId).PW_Question_Text__c +
                ' ' +
                applicationNumber)
                .left(MAX_QUESTION_TEXT);
            fileByQuestion.put(
                answer.questionId,
                new ContentVersion(
                    Title = title,
                    PathOnClient = title + '.' + PW_FileTypes.ofBase64(answer.file.fileBase64),
                    VersionData = EncodingUtil.base64Decode(answer.file.fileBase64),
                    FirstPublishLocationId = applicationId
                )
            );
        }
        if (fileByQuestion.isEmpty()) {
            return documentByQuestion;
        }
        writer.insertAll(fileByQuestion.values());
        Map<Id, ContentVersion> saved = new Map<Id, ContentVersion>(
            writer.versions(new Map<Id, ContentVersion>(fileByQuestion.values()).keySet())
        );
        for (Id questionId : fileByQuestion.keySet()) {
            documentByQuestion.put(questionId, saved.get(fileByQuestion.get(questionId).Id).ContentDocumentId);
        }
        return documentByQuestion;
    }

    private String numberOf(Id applicationId) {
        List<PW_Application__c> saved = Database.queryWithBinds(
            'SELECT Name FROM PW_Application__c WHERE Id = :applicationId LIMIT 1',
            new Map<String, Object>{ 'applicationId' => applicationId },
            mode
        );
        return saved.isEmpty() ? '' : saved[0].Name;
    }

    private Contact newContact(Contact sent, PW_IntakeApplicationsAnswers rules) {
        Contact created = sent.clone(false);
        created.PW_Volunteer_Status__c = 'Applicant';
        for (PW_AnswerInputDto answer : input.answers) {
            PW_Form_Question__c question = questionById.get(answer.questionId);
            rules.fill(created, question, answer);
        }
        return created;
    }

    private PW_Application_Answer__c toRecord(PW_AnswerInputDto answer, Id applicationId, Id documentId) {
        PW_Form_Question__c question = questionById.get(answer.questionId);
        return new PW_Application_Answer__c(
            PW_Application__c = applicationId,
            PW_Form_Question__c = question.Id,
            PW_Question_Text__c = question.PW_Question_Text__c?.left(MAX_QUESTION_TEXT),
            PW_Answer_Text__c = answer.value,
            PW_File_Id__c = documentId
        );
    }

    /**
     * True when a file sent with an answer has a name, fits, and is a PDF, PNG, JPEG, GIF, or HEIC
     * by its first bytes, whatever its name says (A41, RT-31).
     * @param file the file
     * @return whether to accept it
     */
    public static Boolean fileFits(PW_FileInputDto file) {
        return file == null ||
            (fits(file.fileName, MAX_FILE_NAME) &&
            fits(file.fileBase64, MAX_FILE_BASE64) &&
            PW_FileTypes.ofBase64(file.fileBase64) != null &&
            decodes(file.fileBase64));
    }

    /**
     * True when an answer's text fits.
     * @param value the text
     * @return whether it is short enough
     */
    public static Boolean textFits(String value) {
        return value == null || value.length() <= MAX_TEXT;
    }

    /**
     * True when text is a plain email address.
     * @param value the text
     * @return whether it looks like an email address
     */
    public static Boolean isEmail(String value) {
        return EMAIL.matcher(value.trim()).matches();
    }

    private static Boolean decodes(String base64) {
        try {
            return EncodingUtil.base64Decode(base64).size() > 0;
        } catch (Exception error) {
            return false;
        }
    }

    private static Boolean fits(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.length() <= maxLength;
    }

    private static void refuseUnless(Boolean valid, String detail) {
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }

    /**
     * Saves the records an application brings: the new Contact, files, and answers.
     */
    public interface Writer {
        /**
         * Inserts records.
         * @param records the records, all of one type
         */
        void insertAll(List<SObject> records);

        /**
         * Inserts the applicant's new Contact past Alert duplicate rules.
         * @param person the new Contact
         * @return what happened
         */
        PW_IntakeApplicationsNewPerson.Result insertPerson(Contact person);

        /**
         * Keeps what an applicant matched by email typed, where the public form would have inserted
         * their Contact (A41, RT-34).
         * @param application the saved application
         * @param typed what the applicant sent
         */
        void keepAsSent(PW_Application__c application, PW_ApplicationSubmissionDto typed);

        /**
         * Reads saved file versions back for their ContentDocument Ids.
         * @param versionIds the versions
         * @return the versions with ContentDocumentId
         */
        List<ContentVersion> versions(Set<Id> versionIds);
    }

    /**
     * Saves as the running user, for staff typing in a paper application.
     */
    public inherited sharing class UserWriter implements Writer {
        /**
         * Inserts records in user mode.
         * @param records the records
         */
        public void insertAll(List<SObject> records) {
            Database.insert(records, AccessLevel.USER_MODE);
        }

        /**
         * Inserts the new Contact in user mode, past Alert duplicate rules.
         * @param person the new Contact
         * @return what happened
         */
        public PW_IntakeApplicationsNewPerson.Result insertPerson(Contact person) {
            return PW_IntakeApplicationsNewPerson.save(person, AccessLevel.USER_MODE);
        }

        /**
         * Staff see the Contact and type the application themselves, so nothing extra is kept.
         * @param application the saved application
         * @param typed what was typed
         */
        public void keepAsSent(PW_Application__c application, PW_ApplicationSubmissionDto typed) {
            return;
        }

        /**
         * Reads file versions in user mode.
         * @param versionIds the versions
         * @return the versions
         */
        public List<ContentVersion> versions(Set<Id> versionIds) {
            return [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id IN :versionIds WITH USER_MODE];
        }
    }
}
