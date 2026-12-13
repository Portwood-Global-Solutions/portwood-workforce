/**
 * The Courses part of the Training service: courses and their quizzes, enrollment, in-person
 * results, and the quizzes volunteers take in the portal. Staff operations read through
 * PW_TrainingCoursesSelector and write in user mode. Portal operations check the identity here,
 * then read and write through PW_TrainingCoursesSystem, limited to the volunteer's own enrollments.
 */
public with sharing class PW_TrainingCoursesService implements PW_ITrainingCoursesService {
    /** The most records one bulk call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** Label key for a bulk call over MAX_ITEMS. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a record that is gone or hidden. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for a quiz that is not open for the volunteer. */
    public static final String LABEL_QUIZ_CLOSED = 'PW_Error_Trn_Quiz_Closed';
    /** Label key for a quiz sent with a question unanswered. */
    public static final String LABEL_ANSWERS_MISSING = 'PW_Error_Trn_Answers_Missing';
    /** The email sent to each person enrolled. */
    public static final String TEMPLATE_ENROLLMENT = 'PW_Course_Enrollment';

    private static final String PASSED = 'Passed';
    // Why a staff user may not change an enrollment: missing (null), or no edit access (false).
    private static final Map<Boolean, String> EDIT_FAILURE = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_NOT_AUTHORIZED,
        null => LABEL_NOT_FOUND
    };

    private final PW_TrainingCoursesSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_TrainingCoursesService() {
        this.selector = new PW_TrainingCoursesSelector();
    }

    /**
     * Saves and publishes a course and its quiz questions. Saving a course again replaces all of
     * its questions with the ones in the draft.
     * @param draft what the Training screen saves
     * @return the saved course
     */
    public PW_CourseViewDto saveCourse(PW_CourseDraftDto draft) {
        new CourseRules().check(draft);
        requireAccess(
            Schema.SObjectType.PW_Course__c.isCreateable() && Schema.SObjectType.PW_Quiz_Question__c.isCreateable()
        );
        List<PW_Quiz_Question__c> removed = questionsToRemove(draft);
        PW_Course__c course = new PW_Course__c(
            Id = draft.courseId,
            Name = draft.name.trim(),
            PW_Description__c = draft.description,
            PW_Delivery__c = draft.delivery,
            PW_Content_Link__c = draft.contentUrl?.trim(),
            PW_Minimum_Score__c = draft.passingScore,
            PW_Valid_For_Months__c = draft.validForMonths,
            PW_Active__c = true
        );
        Database.upsert(course, AccessLevel.USER_MODE);
        Database.delete(removed, AccessLevel.USER_MODE);
        List<PW_Quiz_Question__c> questions = new List<PW_Quiz_Question__c>();
        for (PW_QuizQuestionDraftDto question : draft.questions) {
            questions.add(
                new PW_Quiz_Question__c(
                    PW_Course__c = course.Id,
                    PW_Prompt__c = question.prompt.trim(),
                    PW_Choices__c = String.join(question.options, '\n'),
                    PW_Right_Choice__c = question.correctIndex + 1,
                    PW_Order__c = questions.size() + 1
                )
            );
        }
        Database.insert(questions, AccessLevel.USER_MODE);
        Map<String, Integer> counts = selector.countEnrollments(new Set<Id>{ course.Id }).get(course.Id);
        return toView(course, questions.size(), counts);
    }

    /**
     * Lists every course the running user can see, with enrollment counts.
     * @return one view per course, by name
     */
    public List<PW_CourseViewDto> listCourses() {
        List<PW_CourseViewDto> views = new List<PW_CourseViewDto>();
        if (!Schema.SObjectType.PW_Course__c.isAccessible()) {
            return views;
        }
        List<PW_Course__c> courses = selector.selectAllCoursesWithQuestions();
        Map<Id, Map<String, Integer>> counts = selector.countEnrollments(new Map<Id, PW_Course__c>(courses).keySet());
        for (PW_Course__c course : courses) {
            views.add(toView(course, course.PW_Quiz_Questions__r.size(), counts.get(course.Id)));
        }
        return views;
    }

    /**
     * Lists everyone enrolled in one course, sorted by name, at most 2,000, with status, score,
     * quiz attempts, and the day they passed. A user who cannot read enrollments is refused.
     * @param courseId the course
     * @return one entry per enrollment
     */
    public List<PW_CourseEnrollmentViewDto> listCourseRoster(Id courseId) {
        requireAccess(Schema.SObjectType.PW_Course_Enrollment__c.isAccessible());
        List<PW_CourseEnrollmentViewDto> roster = new List<PW_CourseEnrollmentViewDto>();
        refuseUnless(
            !selector.selectCourse(courseId).isEmpty(),
            PW_Exception.validation(LABEL_NOT_FOUND, 'The course is gone or hidden')
        );
        for (PW_Course_Enrollment__c enrollment : selector.selectRoster(courseId)) {
            PW_CourseEnrollmentViewDto view = new PW_CourseEnrollmentViewDto();
            view.enrollmentId = enrollment.Id;
            view.contactId = enrollment.PW_Contact__c;
            view.name = enrollment.PW_Contact__r.Name;
            view.status = enrollment.PW_Status__c;
            view.score = PW_TrainingCoursesSystem.toInteger(enrollment.PW_Score__c);
            view.attempts = PW_TrainingCoursesSystem.toInteger(enrollment.PW_Attempts__c ?? 0);
            // Only a pass has a passed day.
            view.passedOn = new Map<String, Date>{ PASSED => enrollment.PW_Completed_On__c }
                .get(enrollment.PW_Status__c);
            roster.add(view);
        }
        return roster;
    }

    /**
     * Enrolls people in a course and emails each new enrollment the link. Someone already enrolled
     * keeps their enrollment and gets no second email.
     * @param courseId the course
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given
     */
    public List<PW_RecordResultDto> enrollInCourse(Id courseId, List<Id> contactIds) {
        return new Enroller(selector).enroll(courseId, contactIds == null ? new List<Id>() : contactIds);
    }

    /**
     * Records in-person results. A pass sets Expires On from the course and creates a Valid
     * Training credential, unless the enrollment already has one.
     * @param results the results, at most 200
     * @return one result per enrollment, in the order given
     */
    public List<PW_RecordResultDto> recordCourseResults(List<PW_CourseResultInputDto> results) {
        return new ResultRecorder().record(results == null ? new List<PW_CourseResultInputDto>() : results);
    }

    /**
     * Gives people whose quiz closed another set of tries: Attempts back to 0 and Status Enrolled.
     * A passed enrollment is left alone.
     * @param enrollmentIds the enrollments, at most 200
     * @return one result per enrollment, in the order given
     */
    public List<PW_RecordResultDto> grantQuizTries(List<Id> enrollmentIds) {
        List<Id> ids = enrollmentIds == null ? new List<Id>() : enrollmentIds;
        Map<Id, String> failureOf = new Map<Id, String>();
        List<PW_Course_Enrollment__c> editable = editableEnrollments(ids, failureOf);
        failureOf.putAll(PW_TrainingCoursesSystem.resetTries(editable));
        return results(ids, failureOf);
    }

    /**
     * The signed-in volunteer's courses.
     * @param identity the resolved portal identity
     * @return their courses, by name
     */
    public List<PW_MyCourseDto> listMyCourses(PW_Identity identity) {
        return PW_TrainingCoursesSystem.myCourses(PW_TrainingCoursesSystem.contactOf(identity));
    }

    /**
     * The quiz for one of the signed-in volunteer's enrollments, without the answers.
     * @param identity the resolved portal identity
     * @param enrollmentId their enrollment
     * @return the questions in order
     */
    public List<PW_PortalQuizQuestionDto> getQuiz(PW_Identity identity, Id enrollmentId) {
        return PW_TrainingCoursesSystem.quiz(PW_TrainingCoursesSystem.contactOf(identity), enrollmentId);
    }

    /**
     * Scores the signed-in volunteer's quiz. A pass completes the course and creates a Valid
     * Training credential with its expiry.
     * @param identity the resolved portal identity
     * @param submission one answer per question
     * @return the score and, on a pass, the credential
     */
    public PW_QuizResultDto submitQuiz(PW_Identity identity, PW_QuizSubmissionDto submission) {
        Id contactId = PW_TrainingCoursesSystem.contactOf(identity);
        requireValid(submission?.enrollmentId != null);
        return PW_TrainingCoursesSystem.submit(contactId, submission);
    }

    // Every question the course has now: saving replaces them all.
    private List<PW_Quiz_Question__c> questionsToRemove(PW_CourseDraftDto draft) {
        Set<Id> asked = new Set<Id>{ draft.courseId };
        asked.remove(null);
        List<PW_Course__c> found = selector.selectCoursesWithQuestions(asked);
        requireValid(found.size() == asked.size());
        List<PW_Quiz_Question__c> current = new List<PW_Quiz_Question__c>();
        for (PW_Course__c existing : found) {
            current.addAll(existing.PW_Quiz_Questions__r);
        }
        requireAccess(current.isEmpty() || Schema.SObjectType.PW_Quiz_Question__c.isDeletable());
        return current;
    }

    private static PW_CourseViewDto toView(PW_Course__c course, Integer questionCount, Map<String, Integer> counts) {
        PW_CourseViewDto view = new PW_CourseViewDto();
        view.courseId = course.Id;
        view.name = course.Name;
        view.delivery = course.PW_Delivery__c;
        view.contentUrl = course.PW_Content_Link__c;
        view.passingScore = PW_TrainingCoursesSystem.toInteger(course.PW_Minimum_Score__c);
        view.validForMonths = PW_TrainingCoursesSystem.toInteger(course.PW_Valid_For_Months__c);
        view.questionCount = questionCount;
        view.active = course.PW_Active__c;
        view.enrolled = counts.get(PW_TrainingCoursesSelector.ALL);
        view.passed = counts.get(PASSED);
        return view;
    }

    // Reads the enrollments in user mode and keeps those the user may edit. failureOf gets each
    // Id's label key, or null for the editable ones.
    private List<PW_Course_Enrollment__c> editableEnrollments(List<Id> ids, Map<Id, String> failureOf) {
        requireAtMost(ids.size());
        requireAccess(Schema.SObjectType.PW_Course_Enrollment__c.isUpdateable());
        Map<Id, PW_Course_Enrollment__c> found = new Map<Id, PW_Course_Enrollment__c>(
            selector.selectEnrollmentsWithCourse(new Set<Id>(ids))
        );
        List<PW_Course_Enrollment__c> editable = new List<PW_Course_Enrollment__c>();
        for (Id enrollmentId : ids) {
            String failure = EDIT_FAILURE.get(found.get(enrollmentId)?.UserRecordAccess.HasEditAccess);
            failureOf.put(enrollmentId, failure);
            editable.addAll(
                failure == null
                    ? new List<PW_Course_Enrollment__c>{ found.get(enrollmentId) }
                    : new List<PW_Course_Enrollment__c>()
            );
        }
        return editable;
    }

    private static List<PW_RecordResultDto> results(List<Id> recordIds, Map<Id, String> failureOf) {
        List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
        for (Id recordId : recordIds) {
            answers.add(result(recordId, failureOf.get(recordId)));
        }
        return answers;
    }

    private static PW_RecordResultDto result(Id recordId, String errorKey) {
        PW_RecordResultDto answer = new PW_RecordResultDto();
        answer.recordId = recordId;
        answer.success = errorKey == null;
        answer.errorKey = errorKey;
        return answer;
    }

    private static void requireAtMost(Integer count) {
        refuseUnless(count <= MAX_ITEMS, PW_Exception.validation(LABEL_TOO_MANY, 'More than 200 at once'));
    }

    private static void requireAccess(Boolean allowed) {
        refuseUnless(allowed, PW_Exception.notAuthorized('The user has no access to Training'));
    }

    private static void requireValid(Boolean valid) {
        refuseUnless(valid, PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check'));
    }

    private static void refuseUnless(Boolean allowed, PW_Exception refusal) {
        if (!allowed) {
            throw refusal;
        }
    }

    private static Boolean anyTrue(List<Boolean> checks) {
        return new Set<Boolean>(checks).contains(true);
    }

    /** Checks a course draft before anything is saved. */
    private inherited sharing class CourseRules {
        private final Set<String> deliveries = new Set<String>{ 'Video', 'Reading', 'In Person', 'Quiz Only' };
        private final Pattern webLink = Pattern.compile('(?i)https?://\\S{1,247}');

        void check(PW_CourseDraftDto draft) {
            requireValid(String.isNotBlank(draft?.name));
            draft.questions = questionsOf(draft);
            List<Boolean> problems = new List<Boolean>{
                draft.name.trim().length() > 80,
                !deliveries.contains(draft.delivery),
                !isLink(draft.contentUrl),
                outside(draft.passingScore, 0, 100),
                outside(draft.validForMonths, 1, 999)
            };
            for (PW_QuizQuestionDraftDto question : draft.questions) {
                problems.addAll(questionProblems(question));
            }
            requireValid(!anyTrue(problems));
            if (draft.delivery == 'Quiz Only' && draft.questions.isEmpty()) {
                throw PW_Exception.validation('PW_Error_Trn_No_Questions', 'A Quiz Only course has no questions');
            }
            if (!draft.questions.isEmpty() && draft.passingScore == null) {
                throw PW_Exception.validation('PW_Error_Trn_No_Min_Score', 'The quiz has no passing score');
            }
        }

        private List<PW_QuizQuestionDraftDto> questionsOf(PW_CourseDraftDto draft) {
            return draft.questions == null ? new List<PW_QuizQuestionDraftDto>() : draft.questions;
        }

        // Blank, or an http or https address with no spaces, at most 255 characters.
        private Boolean isLink(String url) {
            return String.isBlank(url) || webLink.matcher(url.trim()).matches();
        }

        // A question needs a prompt, 2 to 10 one-line options, and a right answer among them.
        private List<Boolean> questionProblems(PW_QuizQuestionDraftDto question) {
            requireValid(String.isNotBlank(question?.prompt) && question.options != null);
            List<Boolean> problems = new List<Boolean>{
                question.prompt.trim().length() > 255,
                outside(question.options.size(), 2, 10),
                String.join(question.options, '\n').length() > 2000,
                outside(question.correctIndex, 0, question.options.size() - 1),
                question.correctIndex == null
            };
            for (String option : question.options) {
                problems.add(String.isBlank(option));
                problems.add(option?.containsAny('\r\n') == true);
            }
            return problems;
        }

        private Boolean outside(Integer value, Integer low, Integer high) {
            return value != null && (value < low || value > high);
        }
    }

    /** Enrolls people in a course and queues their emails. */
    private inherited sharing class Enroller {
        private final PW_TrainingCoursesSelector selector;
        private final Map<Id, PW_RecordResultDto> resultOf = new Map<Id, PW_RecordResultDto>();

        Enroller(PW_TrainingCoursesSelector selector) {
            this.selector = selector;
        }

        List<PW_RecordResultDto> enroll(Id courseId, List<Id> contactIds) {
            requireAtMost(contactIds.size());
            requireAccess(Schema.SObjectType.PW_Course_Enrollment__c.isCreateable());
            if (contactIds.isEmpty()) {
                return new List<PW_RecordResultDto>();
            }
            Set<Id> wanted = new Set<Id>();
            for (Id contactId : contactIds) {
                resultOf.put(contactId, result(contactId, LABEL_NOT_FOUND));
                wanted.add(contactId?.getSobjectType() == Contact.SObjectType ? contactId : null);
            }
            wanted.remove(null);
            List<PW_Course__c> found = selector.selectCourseWithEnrollments(courseId, wanted);
            refuseUnless(!found.isEmpty(), PW_Exception.validation(LABEL_NOT_FOUND, 'The course is gone or hidden'));
            for (PW_Course_Enrollment__c existing : found[0].PW_Enrollments__r) {
                resultOf.put(existing.PW_Contact__c, result(existing.Id, null));
                wanted.remove(existing.PW_Contact__c);
            }
            insertEnrollments(found[0], new List<Id>(wanted));
            List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
            for (Id contactId : contactIds) {
                answers.add(resultOf.get(contactId));
            }
            return answers;
        }

        private void insertEnrollments(PW_Course__c course, List<Id> contactIds) {
            List<PW_Course_Enrollment__c> created = new List<PW_Course_Enrollment__c>();
            for (Id contactId : contactIds) {
                created.add(
                    new PW_Course_Enrollment__c(
                        PW_Contact__c = contactId,
                        PW_Course__c = course.Id,
                        PW_Status__c = 'Enrolled'
                    )
                );
            }
            Map<Id, String> failureOf = PW_TrainingCoursesSystem.failuresOf(
                Database.insert(created, false, AccessLevel.USER_MODE),
                contactIds
            );
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            String base = PW_PortalAddress.baseUrl();
            String link = base == null ? '' : base.removeEnd('/') + '/#/training';
            for (PW_Course_Enrollment__c enrollment : created) {
                resultOf.put(enrollment.PW_Contact__c, result(enrollment.Id, failureOf.get(enrollment.PW_Contact__c)));
                sends.addAll(enrollmentEmail(enrollment, course.Name, link));
            }
            if (!sends.isEmpty()) {
                PW_MessagingServices.sends().sendTemplated(sends);
            }
        }

        // The enrollment email, or none when the enrollment was not saved.
        private List<PW_TemplatedSendDto> enrollmentEmail(
            PW_Course_Enrollment__c enrollment,
            String courseName,
            String link
        ) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = enrollment.PW_Contact__c;
            send.templateKey = TEMPLATE_ENROLLMENT;
            send.relatedRecordId = enrollment.Id;
            send.mergeValues = new Map<String, String>{ 'courseName' => courseName, 'courseLink' => link };
            return enrollment.Id == null ? new List<PW_TemplatedSendDto>() : new List<PW_TemplatedSendDto>{ send };
        }
    }

    /** Records in-person results and the credentials a pass earns. */
    private inherited sharing class ResultRecorder {
        private final Set<String> statuses = new Set<String>{ 'Enrolled', 'In Progress', PASSED, 'Failed', 'Expired' };

        List<PW_RecordResultDto> record(List<PW_CourseResultInputDto> inputs) {
            requireAtMost(inputs.size());
            List<Id> ids = new List<Id>();
            List<Boolean> problems = new List<Boolean>();
            for (PW_CourseResultInputDto input : inputs) {
                requireValid(input?.enrollmentId != null);
                ids.add(input.enrollmentId);
                problems.addAll(
                    new List<Boolean>{
                        !statuses.contains(input.status),
                        input.completedOn == null,
                        outsideScore(input.score)
                    }
                );
            }
            requireValid(!anyTrue(problems) && new Set<Id>(ids).size() == ids.size());
            Map<Id, String> failureOf = new Map<Id, String>();
            List<PW_Course_Enrollment__c> changes = new List<PW_Course_Enrollment__c>();
            Map<Id, PW_Qualification__c> credentialOf = new Map<Id, PW_Qualification__c>();
            Map<Id, PW_Course_Enrollment__c> editable = new Map<Id, PW_Course_Enrollment__c>(
                new PW_TrainingCoursesService().editableEnrollments(ids, failureOf)
            );
            for (PW_CourseResultInputDto input : inputs) {
                changes.addAll(change(editable.get(input.enrollmentId), input, credentialOf));
            }
            List<Id> owners = new List<Id>(credentialOf.keySet());
            failureOf.putAll(
                PW_TrainingCoursesSystem.failuresOf(
                    Database.insert(credentialOf.values(), false, AccessLevel.USER_MODE),
                    owners
                )
            );
            List<PW_Course_Enrollment__c> toSave = new List<PW_Course_Enrollment__c>();
            for (PW_Course_Enrollment__c change : changes) {
                change.PW_Qualification__c = credentialOf.get(change.Id)?.Id;
                toSave.addAll(
                    failureOf.get(change.Id) == null
                        ? new List<PW_Course_Enrollment__c>{ change }
                        : new List<PW_Course_Enrollment__c>()
                );
            }
            failureOf.putAll(
                PW_TrainingCoursesSystem.failuresOf(
                    Database.update(toSave, false, AccessLevel.USER_MODE),
                    new List<Id>(new Map<Id, PW_Course_Enrollment__c>(toSave).keySet())
                )
            );
            return results(ids, failureOf);
        }

        private Boolean outsideScore(Integer score) {
            // A blank score is allowed: Apex compares null as neither below 0 nor above 100.
            return score < 0 || score > 100;
        }

        // The enrollment change for one result, and the credential a first pass earns.
        private List<PW_Course_Enrollment__c> change(
            PW_Course_Enrollment__c enrollment,
            PW_CourseResultInputDto input,
            Map<Id, PW_Qualification__c> credentialOf
        ) {
            if (enrollment == null) {
                return new List<PW_Course_Enrollment__c>();
            }
            Boolean passed = input.status == PASSED;
            Date expiresOn = passed
                ? PW_TrainingCoursesSystem.expiry(input.completedOn, enrollment.PW_Course__r.PW_Valid_For_Months__c)
                : null;
            if (passed && enrollment.PW_Qualification__c == null) {
                credentialOf.put(
                    enrollment.Id,
                    PW_TrainingCoursesSystem.credential(enrollment, input.completedOn, expiresOn)
                );
            }
            return new List<PW_Course_Enrollment__c>{
                new PW_Course_Enrollment__c(
                    Id = enrollment.Id,
                    PW_Status__c = input.status,
                    PW_Score__c = input.score,
                    PW_Completed_On__c = input.completedOn,
                    PW_Expires_On__c = expiresOn
                )
            };
        }
    }
}
