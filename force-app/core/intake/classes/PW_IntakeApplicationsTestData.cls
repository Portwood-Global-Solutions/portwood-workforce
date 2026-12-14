/**
 * Shared setup for the Intake applications tests: the "Volunteer With Us" form from
 * score/acceptance/int.feature, submissions, people, and applications (all through
 * PW_TestDataFactory), and doubles for Screening, Messaging, and Portal Identity that record what
 * Intake asked.
 */
@IsTest
public class PW_IntakeApplicationsTestData {
    /** The form's web address. */
    public static final String SLUG = 'volunteer-with-us';
    /** The required question. */
    public static final String WHY = 'Why do you want to help?';
    /** The question mapped to Birthdate. */
    public static final String BIRTHDAY = 'Your birthday';
    /** The Multi-Select question. */
    public static final String DAYS = 'Days you can come';
    private static final String PROFILE = 'Minimum Access - Salesforce';
    // Question Ids as last read, so submissions can be built inside System.runAs, where a user
    // with no Intake access cannot read the questions.
    private static Map<String, Id> lastQuestions = new Map<String, Id>();
    private static Id lastFormId;

    /**
     * A user with no Portwood access, like the portal guest or Una Unlisted.
     * @return the user
     */
    public static User guest() {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>());
    }

    /**
     * A user with the Coordinator persona, like Casey Coordinator.
     * @return the user
     */
    public static User coordinator() {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>{ 'PW_Coordinator' });
    }

    /**
     * The default Portwood Settings, the Food Bank program, and the active "Volunteer With Us"
     * form with its three questions.
     * @return the form
     */
    public static PW_Intake_Form__c volunteerWithUs() {
        PW_IntakeApplicationsService.settings = new PW_Settings__mdt(
            PW_Form_Min_Seconds__c = 5,
            PW_Applications_Per_Day__c = 3,
            PW_Forms_Per_Hour__c = 30
        );
        PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne();
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'Volunteer With Us')
            .put('PW_Url_Slug__c', SLUG)
            .put('PW_Program__c', program.Id)
            .put('PW_Active__c', true)
            .insertOne();
        lastFormId = form.Id;
        PW_TestDataFactoryIntake.formQuestion()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    question(form.Id, 1, WHY + '|Long Text|true'),
                    question(form.Id, 2, BIRTHDAY + '|Date|false|Birthdate'),
                    question(form.Id, 3, DAYS + '|Multi-Select|false')
                }
            );
        questions();
        return form;
    }

    /**
     * A Form Question row.
     * @param formId the form
     * @param order the order
     * @param spec text|answer type|required|maps to field (the last is optional)
     * @return the row
     */
    public static Map<Schema.SObjectField, Object> question(Id formId, Integer order, String spec) {
        List<String> parts = spec.split('\\|');
        String answerType = parts[1];
        return new Map<Schema.SObjectField, Object>{
            PW_Form_Question__c.PW_Intake_Form__c => formId,
            PW_Form_Question__c.PW_Order__c => order,
            PW_Form_Question__c.PW_Question_Text__c => parts[0],
            PW_Form_Question__c.PW_Answer_Type__c => answerType,
            PW_Form_Question__c.PW_Required__c => parts[2] == 'true',
            PW_Form_Question__c.PW_Options__c => answerType == 'Multi-Select' ? 'Monday\nSaturday' : null,
            PW_Form_Question__c.PW_Maps_To_Field__c => parts.size() > 3 ? parts[3] : null
        };
    }

    /**
     * Every question's Id by its text; also kept for submission.
     * @return the Ids
     */
    public static Map<String, Id> questions() {
        Map<String, Id> idByText = new Map<String, Id>();
        for (PW_Form_Question__c row : [
            SELECT Id, PW_Question_Text__c
            FROM PW_Form_Question__c
            WHERE PW_Intake_Form__c != NULL
            LIMIT 500
        ]) {
            idByText.put(row.PW_Question_Text__c, row.Id);
        }
        lastQuestions = idByText;
        return idByText;
    }

    /**
     * One answer.
     * @param questionId the question
     * @param value the answer
     * @return the answer
     */
    public static PW_AnswerInputDto answer(Id questionId, String value) {
        PW_AnswerInputDto answer = new PW_AnswerInputDto();
        answer.questionId = questionId;
        answer.value = value;
        return answer;
    }

    /**
     * A submission to the form with every required answer and a Multi-Select answer, started two
     * minutes ago, with a real formStamp for the form volunteerWithUs made, issued then (A41,
     * RT-38). Uses the questions as last read by volunteerWithUs or questions.
     * @param fullName first and last name, split at the first space
     * @param email the email
     * @return the submission
     */
    public static PW_ApplicationSubmissionDto submission(String fullName, String email) {
        Map<String, Id> ids = lastQuestions;
        PW_ApplicationSubmissionDto submission = new PW_ApplicationSubmissionDto();
        submission.formSlug = SLUG;
        submission.firstName = fullName.substringBefore(' ');
        submission.lastName = fullName.substringAfter(' ');
        submission.email = email;
        submission.startedAt = Datetime.now().addMinutes(-2);
        submission.formStamp = lastFormId == null
            ? null
            : PW_IntakeFormStamp.stampFor(lastFormId, submission.startedAt);
        submission.answers = new List<PW_AnswerInputDto>{
            answer(ids.get(WHY), 'I like to help'),
            answer(ids.get(DAYS), 'Monday;Saturday')
        };
        return submission;
    }

    /**
     * Adds a required File question, Your resume, to the form and returns a submission that answers
     * it with a small text file. Run it as an admin: it reads the questions.
     * @param formId the form
     * @param fullName first and last name, split at the first space
     * @param email the email
     * @return the submission
     */
    public static PW_ApplicationSubmissionDto withResume(Id formId, String fullName, String email) {
        PW_TestDataFactoryIntake.formQuestion()
            .insertRows(new List<Map<Schema.SObjectField, Object>>{ question(formId, 4, 'Your resume|File|true') });
        Id resumeId = questions().get('Your resume');
        PW_ApplicationSubmissionDto sent = submission(fullName, email);
        sent.formStamp = PW_IntakeFormStamp.stampFor(formId, sent.startedAt);
        PW_AnswerInputDto resume = answer(resumeId, null);
        resume.file = new PW_FileInputDto();
        resume.file.fileName = 'resume.pdf';
        // A41 (RT-31): only a real document or picture is taken, judged by its first bytes.
        resume.file.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('%PDF-1.7\n% ' + fullName + '\n%%EOF'));
        sent.answers.add(resume);
        return sent;
    }

    /**
     * A Prospect Contact.
     * @param fullName first and last name, split at the first space
     * @param email the email, or null
     * @param phone the phone, or null
     * @return the saved Contact
     */
    public static Contact person(String fullName, String email, String phone) {
        return PW_TestDataFactory.contact()
            .put('FirstName', fullName.substringBefore(' '))
            .put('LastName', fullName.substringAfter(' '))
            .withEmail(email)
            .put('Phone', phone)
            .withVolunteerStatus('Prospect')
            .insertOne();
    }

    /**
     * Applicant Contacts with plain names.
     * @param count how many
     * @return their Ids
     */
    public static List<Id> people(Integer count) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Pat',
                    Contact.LastName => 'Person ' + i,
                    Contact.Email => 'pat.person' +
                    i +
                    '@example.org',
                    Contact.PW_Volunteer_Status__c => 'Applicant'
                }
            );
        }
        return new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(rows)).keySet());
    }

    /**
     * Applications for the form, one per person, oldest first.
     * @param formId the form
     * @param contactIds the applicants
     * @param status the status
     * @return the saved applications
     */
    public static List<PW_Application__c> applications(Id formId, List<Id> contactIds, String status) {
        Id programId = [SELECT PW_Program__c FROM PW_Intake_Form__c WHERE Id = :formId].PW_Program__c;
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < contactIds.size(); i++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Application__c.PW_Contact__c => contactIds[i],
                    PW_Application__c.PW_Intake_Form__c => formId,
                    PW_Application__c.PW_Program__c => programId,
                    PW_Application__c.PW_Status__c => status,
                    PW_Application__c.PW_Submitted_On__c => Datetime.now().addDays(i - contactIds.size())
                }
            );
        }
        return PW_TestDataFactoryIntake.application().insertRows(rows);
    }

    /**
     * Swaps in the doubles for Screening, Messaging, and Portal Identity, and sets a Sender Address
     * so auto-approve may send.
     * @return what they record
     */
    public static Recorder installDoubles() {
        Recorder recorder = new Recorder();
        PW_IntakeAutoApproveSystem.senderOverride = 'volunteers@example.org';
        PW_ServiceRegistry.setOverride('PW_ScreeningPipelineService', new ScreeningDouble(recorder));
        PW_ServiceRegistry.setOverride('PW_ScreeningApprovalService', new ApprovalDouble(recorder));
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new MessagingDouble(recorder));
        PW_ServiceRegistry.setOverride('PW_PortalIdentitySignInService', new IdentityDouble(recorder));
        return recorder;
    }

    /**
     * What Intake asked of the other services.
     */
    public class Recorder {
        /** The plan people were enrolled in. */
        public Id enrolledPlan;
        /** The people enrolled. */
        public List<Id> enrolled = new List<Id>();
        /** The people welcome links were asked for. */
        public List<Id> linksFor = new List<Id>();
        /** The emails asked for. */
        public List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        /** When true, enrolling approved people throws, as an unexpected failure would. */
        public Boolean enrollThrows = false;
    }

    /**
     * Records the enrollments of approved people (Screening.enrollApprovedVolunteers).
     */
    public class ApprovalDouble implements PW_IScreeningApprovalService {
        private final Recorder recorder;

        ApprovalDouble(Recorder recorder) {
            this.recorder = recorder;
        }

        /**
         * Records the enrollment, or throws when the recorder says so.
         * @param planId the plan
         * @param contactIds the people
         * @return no results
         */
        public List<PW_RecordResultDto> enrollApprovedVolunteers(Id planId, List<Id> contactIds) {
            if (recorder.enrollThrows) {
                throw new DmlException('Screening is down');
            }
            recorder.enrolledPlan = planId;
            recorder.enrolled.addAll(contactIds);
            return new List<PW_RecordResultDto>();
        }
    }

    /**
     * Records enrollments; every other Screening operation answers null.
     */
    public class ScreeningDouble implements PW_IScreeningPipelineService {
        private final Recorder recorder;

        ScreeningDouble(Recorder recorder) {
            this.recorder = recorder;
        }

        /**
         * Records the enrollment.
         * @param planId the plan
         * @param contactIds the people
         * @return no results
         */
        public List<PW_RecordResultDto> enrollVolunteers(Id planId, List<Id> contactIds) {
            recorder.enrolledPlan = planId;
            recorder.enrolled.addAll(contactIds);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param draft unused
         * @return null
         */
        public PW_ScreeningPlanDraftDto savePlan(PW_ScreeningPlanDraftDto draft) {
            return null;
        }

        /**
         * Not used.
         * @return null
         */
        public List<PW_ScreeningPlanViewDto> listPlans() {
            return null;
        }

        /**
         * Not used.
         * @param planId unused
         * @return null
         */
        public List<PW_ScreeningBoardColumnDto> getBoard(Id planId) {
            return null;
        }

        /**
         * Not used.
         * @param decision unused
         * @return null
         */
        public List<PW_ScreeningCardDto> decideSteps(PW_StepDecisionDto decision) {
            return null;
        }

        /**
         * Not used.
         * @param request unused
         * @return null
         */
        public PW_ScreeningCardDto scheduleInterview(PW_InterviewRequestDto request) {
            return null;
        }

        /**
         * Not used.
         * @param contactIds unused
         * @param roleIds unused
         * @return null
         */
        public List<PW_ClearanceViewDto> getClearance(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }

        /**
         * Not used.
         * @param contactIds unused
         * @param roleIds unused
         * @return null
         */
        public List<PW_ClearanceViewDto> getClearanceAsSystem(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @return null
         */
        public List<PW_MyScreeningStepDto> listMyScreeningSteps(PW_Identity identity) {
            return null;
        }
    }

    /**
     * Records templated sends.
     */
    public class MessagingDouble implements PW_IMessagingSendsService {
        private final Recorder recorder;

        MessagingDouble(Recorder recorder) {
            this.recorder = recorder;
        }

        /**
         * Records the sends.
         * @param sends the sends
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            recorder.sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf unused
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    /**
     * Answers welcome links with a key after "#"; every other Portal Identity operation answers
     * null.
     */
    public class IdentityDouble implements PW_IPortalIdentitySignInService {
        private final Recorder recorder;

        IdentityDouble(Recorder recorder) {
            this.recorder = recorder;
        }

        /**
         * Records the people and answers a link each.
         * @param contactIds the people
         * @return one link each
         */
        public List<PW_WelcomeLinkDto> issueWelcomeLinks(List<Id> contactIds) {
            recorder.linksFor.addAll(contactIds);
            List<PW_WelcomeLinkDto> links = new List<PW_WelcomeLinkDto>();
            for (Id contactId : contactIds) {
                PW_WelcomeLinkDto link = new PW_WelcomeLinkDto();
                link.contactId = contactId;
                link.loginLink = 'https://portal.example/#key-' + contactId;
                links.add(link);
            }
            return links;
        }

        /**
         * Not used.
         * @param request unused
         * @return null
         */
        public PW_SignInAckDto requestSignIn(PW_SignInRequestDto request) {
            return null;
        }

        /**
         * Not used.
         * @param linkKey unused
         * @param deviceLabel unused
         * @return null
         */
        public PW_PortalSessionInfoDto exchangeLink(String linkKey, String deviceLabel) {
            return null;
        }

        /**
         * Not used.
         * @param exchange unused
         * @param deviceLabel unused
         * @return null
         */
        public PW_PortalSessionInfoDto exchangeCode(PW_CodeExchangeDto exchange, String deviceLabel) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @return null
         */
        public PW_SubmitResultDto signOut(PW_Identity identity) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @return null
         */
        public PW_WhoAmIDto whoAmI(PW_Identity identity) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @return null
         */
        public List<PW_DeviceSessionViewDto> listMySessions(PW_Identity identity) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @param sessionId unused
         * @return null
         */
        public List<PW_DeviceSessionViewDto> revokeMySession(PW_Identity identity, Id sessionId) {
            return null;
        }

        /**
         * Not used.
         * @param contactIds unused
         * @return 0
         */
        public Integer revokeSessions(List<Id> contactIds) {
            return 0;
        }
    }
}
