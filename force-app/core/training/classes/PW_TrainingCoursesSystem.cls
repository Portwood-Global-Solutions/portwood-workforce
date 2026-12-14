/**
 * The portal quiz and the other system-mode work of the Courses part of the Training service.
 *
 * Why without sharing: the portal calls listMyCourses, getQuiz, and submitQuiz as the site guest
 * user, who has no object or field access by design. PW_TrainingCoursesService checks the resolved
 * identity first and passes only its Contact; every read here is filtered to that Contact, and every
 * write is to that Contact's own enrollment or credential. Quiz answers never leave this class.
 * grantQuizTries also writes here, after the service read the enrollments in user mode and kept
 * only those the user may edit, because Attempts is read-only for everyone and only Portwood code
 * sets it. The pure helpers at the end (credentials, expiry, save failures) serve both classes and
 * touch no data.
 */
public without sharing class PW_TrainingCoursesSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final String PASSED = 'Passed';
    private static final Map<StatusCode, String> KEY_OF_CODE = new Map<StatusCode, String>{
        StatusCode.INSUFFICIENT_ACCESS_OR_READONLY => PW_Exception.LABEL_NOT_AUTHORIZED,
        StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY => PW_Exception.LABEL_NOT_AUTHORIZED,
        StatusCode.ENTITY_IS_DELETED => PW_TrainingCoursesService.LABEL_NOT_FOUND,
        StatusCode.INVALID_CROSS_REFERENCE_KEY => PW_TrainingCoursesService.LABEL_NOT_FOUND
    };
    private static final Integer DEFAULT_QUIZ_TRIES = 3;
    private static final Set<String> OPEN_STATUSES = new Set<String>{ 'Enrolled', 'In Progress', 'Failed' };

    /**
     * The signed-in volunteer's courses, by course name.
     * @param contactId the signed-in volunteer
     * @return their courses
     */
    public static List<PW_MyCourseDto> myCourses(Id contactId) {
        List<PW_MyCourseDto> courses = new List<PW_MyCourseDto>();
        for (PW_Course_Enrollment__c enrollment : [
            SELECT
                Id,
                PW_Course__c,
                PW_Status__c,
                PW_Score__c,
                PW_Completed_On__c,
                PW_Expires_On__c,
                PW_Course__r.Name,
                PW_Course__r.PW_Delivery__c,
                PW_Course__r.PW_Content_Link__c
            FROM PW_Course_Enrollment__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Course__r.Name, Id
            LIMIT :MAX_ROWS
        ]) {
            PW_MyCourseDto course = new PW_MyCourseDto();
            course.enrollmentId = enrollment.Id;
            course.courseId = enrollment.PW_Course__c;
            course.name = enrollment.PW_Course__r.Name;
            course.delivery = enrollment.PW_Course__r.PW_Delivery__c;
            course.status = enrollment.PW_Status__c;
            course.score = toInteger(enrollment.PW_Score__c);
            course.completedOn = enrollment.PW_Completed_On__c;
            course.expiresOn = enrollment.PW_Expires_On__c;
            course.contentUrl = enrollment.PW_Course__r.PW_Content_Link__c;
            courses.add(course);
        }
        return courses;
    }

    /**
     * The quiz for one of the volunteer's open enrollments, without the answers.
     * @param contactId the signed-in volunteer
     * @param enrollmentId the enrollment the portal named
     * @return the questions in order
     */
    public static List<PW_PortalQuizQuestionDto> quiz(Id contactId, Id enrollmentId) {
        return new Quiz().questionsFor(contactId, enrollmentId);
    }

    /**
     * Scores the volunteer's quiz and saves the try. A pass completes the course and creates a
     * Valid Training credential with its expiry.
     * @param contactId the signed-in volunteer
     * @param submission one answer per question
     * @return the score and, on a pass, the credential
     */
    public static PW_QuizResultDto submit(Id contactId, PW_QuizSubmissionDto submission) {
        return new Quiz().score(contactId, submission);
    }

    /**
     * Sets Attempts back to 0 and Status to Enrolled, except on passed enrollments.
     * @param enrollments enrollments the user may edit, read in user mode by the service
     * @return the label key of each enrollment that was not reset, by Id
     */
    public static Map<Id, String> resetTries(List<PW_Course_Enrollment__c> enrollments) {
        Map<Id, String> failureOf = new Map<Id, String>();
        List<PW_Course_Enrollment__c> resets = new List<PW_Course_Enrollment__c>();
        List<Id> resetIds = new List<Id>();
        for (PW_Course_Enrollment__c enrollment : enrollments) {
            if (enrollment.PW_Status__c == PASSED) {
                failureOf.put(enrollment.Id, PW_Exception.LABEL_VALIDATION);
            } else {
                resets.add(
                    new PW_Course_Enrollment__c(Id = enrollment.Id, PW_Attempts__c = 0, PW_Status__c = 'Enrolled')
                );
                resetIds.add(enrollment.Id);
            }
        }
        failureOf.putAll(failuresOf(Database.update(resets, false, AccessLevel.SYSTEM_MODE), resetIds));
        return failureOf;
    }

    /**
     * How many times a volunteer may take a quiz: Quiz Tries in Portwood Settings, or 3.
     * @return the number of tries, at least 1
     */
    public static Integer quizTries() {
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Quiz_Attempts__c;
        return configured == null || configured < 1 ? DEFAULT_QUIZ_TRIES : configured.intValue();
    }

    /**
     * The label key of each failed save.
     * @param saved the save results
     * @param keys the Id to report each result under, in the same order
     * @return the label key of each failure: Not Authorized, Not Found, or Validation
     */
    public static Map<Id, String> failuresOf(List<Database.SaveResult> saved, List<Id> keys) {
        Map<Id, String> failureOf = new Map<Id, String>();
        for (Integer index = 0; index < saved.size(); index++) {
            if (!saved[index].isSuccess()) {
                failureOf.put(keys[index], labelOf(saved[index].getErrors()[0].getStatusCode()));
            }
        }
        return failureOf;
    }

    private static String labelOf(StatusCode code) {
        return KEY_OF_CODE.containsKey(code) ? KEY_OF_CODE.get(code) : PW_Exception.LABEL_VALIDATION;
    }

    /**
     * The Valid Training credential a pass earns.
     * @param enrollment the passed enrollment, with its course name
     * @param issuedOn the day of the pass
     * @param expiresOn the last day it counts, or null
     * @return the credential, not saved
     */
    public static PW_Qualification__c credential(PW_Course_Enrollment__c enrollment, Date issuedOn, Date expiresOn) {
        return new PW_Qualification__c(
            PW_Contact__c = enrollment.PW_Contact__c,
            PW_Course__c = enrollment.PW_Course__c,
            PW_Qualification_Type__c = 'Training',
            PW_Qualification_Name__c = enrollment.PW_Course__r.Name.left(80),
            PW_Status__c = 'Valid',
            PW_Issued_On__c = issuedOn,
            PW_Expires_On__c = expiresOn
        );
    }

    /**
     * When a pass runs out.
     * @param fromDay the day of the pass
     * @param months Valid For (Months) of the course, or null for never
     * @return the expiry day, or null
     */
    public static Date expiry(Date fromDay, Decimal months) {
        return months == null ? null : fromDay.addMonths(months.intValue());
    }

    /**
     * A number field as an Integer.
     * @param value the field value
     * @return the whole number, or null
     */
    public static Integer toInteger(Decimal value) {
        return value == null ? null : value.intValue();
    }

    /**
     * The signed-in volunteer, or a Not Authorized refusal when the identity cannot act for itself.
     * @param identity the resolved portal identity
     * @return the volunteer's Contact
     */
    public static Id contactOf(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
        return identity.contactId;
    }

    /** Opens and scores the quiz of one of the volunteer's own enrollments. */
    private without sharing class Quiz {
        List<PW_PortalQuizQuestionDto> questionsFor(Id contactId, Id enrollmentId) {
            List<PW_PortalQuizQuestionDto> questions = new List<PW_PortalQuizQuestionDto>();
            for (PW_Quiz_Question__c question : questionsOf(openEnrollment(contactId, enrollmentId))) {
                PW_PortalQuizQuestionDto portalQuestion = new PW_PortalQuizQuestionDto();
                portalQuestion.questionId = question.Id;
                portalQuestion.prompt = question.PW_Prompt__c;
                portalQuestion.options = optionsOf(question);
                questions.add(portalQuestion);
            }
            return questions;
        }

        PW_QuizResultDto score(Id contactId, PW_QuizSubmissionDto submission) {
            PW_Course_Enrollment__c enrollment = openEnrollment(contactId, submission?.enrollmentId);
            List<PW_Quiz_Question__c> questions = questionsOf(enrollment);
            Map<Id, Integer> answerOf = answersFor(submission, questions);
            Decimal right = 0;
            for (PW_Quiz_Question__c question : questions) {
                right += answerOf.get(question.Id) + 1 == question.PW_Right_Choice__c ? 1 : 0;
            }
            PW_QuizResultDto quizResult = new PW_QuizResultDto();
            quizResult.score = (right * 100 / questions.size()).round(System.RoundingMode.HALF_UP).intValue();
            quizResult.passed = quizResult.score >= enrollment.PW_Course__r.PW_Minimum_Score__c;
            PW_Course_Enrollment__c change = new PW_Course_Enrollment__c(
                Id = enrollment.Id,
                PW_Attempts__c = attemptsOf(enrollment) + 1,
                PW_Score__c = quizResult.score,
                PW_Status__c = quizResult.passed ? PASSED : 'Failed'
            );
            if (quizResult.passed) {
                change.PW_Completed_On__c = Date.today();
                change.PW_Expires_On__c = expiry(Date.today(), enrollment.PW_Course__r.PW_Valid_For_Months__c);
                PW_Qualification__c earned = credential(enrollment, Date.today(), change.PW_Expires_On__c);
                Database.insert(earned, AccessLevel.SYSTEM_MODE);
                change.PW_Qualification__c = earned.Id;
            }
            Database.update(change, AccessLevel.SYSTEM_MODE);
            quizResult.credentialId = change.PW_Qualification__c;
            quizResult.expiresOn = change.PW_Expires_On__c;
            return quizResult;
        }

        // The volunteer's own enrollment, if its quiz is open: not passed or expired, with tries left.
        private PW_Course_Enrollment__c openEnrollment(Id contactId, Id enrollmentId) {
            List<PW_Course_Enrollment__c> found = [
                SELECT
                    Id,
                    PW_Contact__c,
                    PW_Course__c,
                    PW_Status__c,
                    PW_Attempts__c,
                    PW_Course__r.Name,
                    PW_Course__r.PW_Minimum_Score__c,
                    PW_Course__r.PW_Valid_For_Months__c
                FROM PW_Course_Enrollment__c
                WHERE Id = :enrollmentId AND PW_Contact__c = :contactId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (found.isEmpty()) {
                // A21: a record outside the signed-in volunteer's scope is Not Found; Not Authorized is
                // only for a missing, expired, or wrong-scope session.
                throw PW_Exception.validation(
                    PW_TrainingCoursesService.LABEL_NOT_FOUND,
                    'Not one of the volunteer\'s enrollments'
                );
            }
            Boolean closed = new Set<Boolean>{
                    !OPEN_STATUSES.contains(found[0].PW_Status__c),
                    attemptsOf(found[0]) >= quizTries(),
                    found[0].PW_Course__r.PW_Minimum_Score__c == null
                }
                .contains(true);
            if (closed) {
                throw PW_Exception.validation(
                    PW_TrainingCoursesService.LABEL_QUIZ_CLOSED,
                    'The quiz is closed for this enrollment'
                );
            }
            return found[0];
        }

        private List<PW_Quiz_Question__c> questionsOf(PW_Course_Enrollment__c enrollment) {
            List<PW_Quiz_Question__c> questions = [
                SELECT Id, PW_Prompt__c, PW_Choices__c, PW_Right_Choice__c
                FROM PW_Quiz_Question__c
                WHERE PW_Course__c = :enrollment.PW_Course__c
                WITH SYSTEM_MODE
                ORDER BY PW_Order__c NULLS LAST, Id
                LIMIT :MAX_ROWS
            ];
            if (questions.isEmpty()) {
                throw PW_Exception.validation(PW_TrainingCoursesService.LABEL_QUIZ_CLOSED, 'The course has no quiz');
            }
            return questions;
        }

        // One answer index per question of this quiz, each among its options.
        private Map<Id, Integer> answersFor(PW_QuizSubmissionDto submission, List<PW_Quiz_Question__c> questions) {
            Map<Id, Integer> given = givenAnswers(submission);
            Map<Id, Integer> answerOf = new Map<Id, Integer>();
            for (PW_Quiz_Question__c question : questions) {
                Integer answer = given.remove(question.Id);
                refuseIf(
                    !new Set<Integer>(rangeOf(optionsOf(question).size())).contains(answer),
                    PW_TrainingCoursesService.LABEL_ANSWERS_MISSING,
                    'A question has no answer'
                );
                answerOf.put(question.Id, answer);
            }
            refuseIf(!given.isEmpty(), PW_Exception.LABEL_VALIDATION, 'An answer is for a question not in this quiz');
            return answerOf;
        }

        // The answers sent, by question; the two lists must be the same length.
        private Map<Id, Integer> givenAnswers(PW_QuizSubmissionDto submission) {
            List<Id> questionIds = submission.questionIds == null ? new List<Id>() : submission.questionIds;
            List<Integer> answers = submission.answerIndexes == null ? new List<Integer>() : submission.answerIndexes;
            refuseIf(
                questionIds.size() != answers.size(),
                PW_TrainingCoursesService.LABEL_ANSWERS_MISSING,
                'Each question needs one answer'
            );
            Map<Id, Integer> given = new Map<Id, Integer>();
            for (Integer index = 0; index < questionIds.size(); index++) {
                given.put(questionIds[index], answers[index]);
            }
            return given;
        }

        private void refuseIf(Boolean refused, String labelKey, String detail) {
            if (refused) {
                throw PW_Exception.validation(labelKey, detail);
            }
        }

        private List<Integer> rangeOf(Integer count) {
            List<Integer> range = new List<Integer>();
            for (Integer index = 0; index < count; index++) {
                range.add(index);
            }
            return range;
        }

        private List<String> optionsOf(PW_Quiz_Question__c question) {
            return String.isBlank(question.PW_Choices__c) ? new List<String>() : question.PW_Choices__c.split('\n');
        }

        private Integer attemptsOf(PW_Course_Enrollment__c enrollment) {
            return enrollment.PW_Attempts__c == null ? 0 : enrollment.PW_Attempts__c.intValue();
        }
    }
}
