/**
 * Tests for PW_TrainingCoursesSystem (TRN-001): portal reads stay inside the signed-in volunteer's
 * own enrollments, and the writes save what the service scored. Also the portal operations of
 * PW_TrainingCoursesService, which read and write only through this class.
 */
@IsTest(testFor='ApexClass:PW_TrainingCoursesSystem, ApexClass:PW_TrainingCoursesService')
private class PW_TrainingCoursesSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    // A course with three questions; the first option is always the right one.
    private static PW_Course__c quizCourse(Integer minimum, Integer months) {
        PW_Course__c course = PW_TestDataFactoryTraining.course()
            .put('Name', 'Safe Lifting')
            .put('PW_Minimum_Score__c', minimum)
            .put('PW_Valid_For_Months__c', months)
            .insertOne();
        PW_TestDataFactoryTraining.quizQuestion()
            .withCourse(course.Id)
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{ PW_Quiz_Question__c.PW_Order__c => 1 },
                    new Map<SObjectField, Object>{ PW_Quiz_Question__c.PW_Order__c => 2 },
                    new Map<SObjectField, Object>{ PW_Quiz_Question__c.PW_Order__c => 3 }
                }
            );
        return course;
    }

    private static PW_Course_Enrollment__c enrolledAs(Id contactId, Id courseId, String status) {
        return PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(contactId)
            .withCourse(courseId)
            .withStatus(status)
            .put('PW_Attempts__c', 0)
            .insertOne();
    }

    // An enrollment whose quiz tries are all used up.
    private static PW_Course_Enrollment__c usedUp(Id contactId, Id courseId) {
        return PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(contactId)
            .withCourse(courseId)
            .withStatus('Failed')
            .put('PW_Attempts__c', PW_TrainingCoursesSystem.quizTries())
            .insertOne();
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    // Answers every question of the enrollment's quiz, the first rightCount of them right.
    private static PW_QuizSubmissionDto answers(Id enrollmentId, Integer rightCount) {
        Id courseId = [SELECT PW_Course__c FROM PW_Course_Enrollment__c WHERE Id = :enrollmentId WITH SYSTEM_MODE]
        .PW_Course__c;
        PW_QuizSubmissionDto submission = new PW_QuizSubmissionDto();
        submission.enrollmentId = enrollmentId;
        submission.questionIds = new List<Id>();
        submission.answerIndexes = new List<Integer>();
        for (PW_Quiz_Question__c question : [
            SELECT Id
            FROM PW_Quiz_Question__c
            WHERE PW_Course__c = :courseId
            WITH SYSTEM_MODE
            ORDER BY PW_Order__c NULLS LAST, Id
        ]) {
            submission.answerIndexes.add(submission.questionIds.size() < rightCount ? 0 : 1);
            submission.questionIds.add(question.Id);
        }
        return submission;
    }

    private static PW_Course_Enrollment__c reload(Id enrollmentId) {
        return [
            SELECT PW_Status__c, PW_Score__c, PW_Attempts__c, PW_Completed_On__c, PW_Qualification__c
            FROM PW_Course_Enrollment__c
            WHERE Id = :enrollmentId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer credentialCount() {
        return [SELECT COUNT() FROM PW_Qualification__c WITH SYSTEM_MODE LIMIT 10000];
    }

    private static void assertRefused(String labelKey, Exception error) {
        Assert.isTrue(error instanceof PW_Exception, 'The refusal should be a PW_Exception: ' + error);
        Assert.areEqual(labelKey, ((PW_Exception) error).getLabelKey(), 'The refusal should carry ' + labelKey);
    }

    @IsTest
    static void resetTriesLeavesPassedEnrollmentsAlone() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_Course__c course = quizCourse(60, null);
            PW_Course_Enrollment__c failed = usedUp(people[0].Id, course.Id);
            PW_Course_Enrollment__c passed = enrolledAs(people[1].Id, course.Id, 'Passed');

            Test.startTest();
            Map<Id, String> failureOf = PW_TrainingCoursesSystem.resetTries(
                new List<PW_Course_Enrollment__c>{ failed, passed }
            );
            Test.stopTest();

            Assert.isFalse(failureOf.containsKey(failed.Id), 'The used-up enrollment should be reset');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, failureOf.get(passed.Id), 'A pass is left alone');
            PW_Course_Enrollment__c reset = reload(failed.Id);
            Assert.areEqual('Enrolled', reset.PW_Status__c, 'The enrollment should be Enrolled again');
            Assert.areEqual(0, reset.PW_Attempts__c, 'Attempts should be back to 0');
            Assert.areEqual('Passed', reload(passed.Id).PW_Status__c, 'The pass should not change');
        }
    }

    // Portal operations through the service ------------------------------------------------------------------------------------

    @IsTest
    static void listMyCoursesShowsOnlyTheSignedInVolunteersCourses() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_Course__c lifting = PW_TestDataFactoryTraining.course().put('Name', 'Safe Lifting').insertOne();
            PW_Course__c food = PW_TestDataFactoryTraining.course().put('Name', 'Food Handling').insertOne();
            PW_Course__c forklift = PW_TestDataFactoryTraining.course().put('Name', 'Forklift Basics').insertOne();
            enrolledAs(people[0].Id, lifting.Id, 'Enrolled');
            PW_TestDataFactoryTraining.courseEnrollment()
                .withContact(people[0].Id)
                .withCourse(food.Id)
                .withStatus('Passed')
                .withScore(90)
                .put('PW_Completed_On__c', Date.today().addMonths(-1))
                .put('PW_Expires_On__c', Date.today().addYears(1))
                .insertOne();
            enrolledAs(people[1].Id, forklift.Id, 'Enrolled');

            Test.startTest();
            List<PW_MyCourseDto> courses = new PW_TrainingCoursesService().listMyCourses(signedIn(people[0].Id));
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, courses.size(), 'Ana should see her 2 courses only');
            Assert.areEqual('Food Handling', courses[0].name, 'Courses should be listed by name');
            Assert.areEqual('Passed', courses[0].status, 'Food Handling is passed');
            Assert.areEqual(90, courses[0].score, 'The score should be shown');
            Assert.areEqual(Date.today().addYears(1), courses[0].expiresOn, 'The expiry should be shown');
            Assert.areEqual('Enrolled', courses[1].status, 'Safe Lifting is enrolled');
            Assert.isTrue(queries <= 2, 'listMyCourses should stay within 2 SOQL');
        }
    }

    @IsTest
    static void getQuizHidesTheAnswers() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, 12);
            PW_Course_Enrollment__c enrolled = enrolledAs(ana.Id, course.Id, 'Enrolled');

            Test.startTest();
            List<PW_PortalQuizQuestionDto> quiz = new PW_TrainingCoursesService()
                .getQuiz(signedIn(ana.Id), enrolled.Id);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(3, quiz.size(), 'All 3 questions should be sent');
            Assert.areEqual(new List<String>{ 'Yes', 'No' }, quiz[0].options, 'Each question should carry its options');
            String json = JSON.serialize(quiz);
            Assert.isFalse(
                json.containsIgnoreCase('correct') || json.containsIgnoreCase('right'),
                'The answer must not carry the right choice'
            );
            Assert.isTrue(queries <= 2, 'getQuiz should stay within 2 SOQL');
        }
    }

    @IsTest
    static void getQuizIsClosedForExpiredPassedAndUsedUpEnrollments() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, null);
            PW_Course__c inPerson = PW_TestDataFactoryTraining.course().put('PW_Delivery__c', 'In Person').insertOne();
            List<PW_Course_Enrollment__c> closed = new List<PW_Course_Enrollment__c>{
                enrolledAs(ana.Id, course.Id, 'Expired'),
                enrolledAs(ana.Id, course.Id, 'Passed'),
                usedUp(ana.Id, course.Id),
                enrolledAs(ana.Id, inPerson.Id, 'Enrolled')
            };
            for (PW_Course_Enrollment__c enrolled : closed) {
                try {
                    new PW_TrainingCoursesService().getQuiz(signedIn(ana.Id), enrolled.Id);
                    Assert.fail('The quiz should be closed for a ' + enrolled.PW_Status__c + ' enrollment');
                } catch (Exception error) {
                    assertRefused('PW_Error_Trn_Quiz_Closed', error);
                }
            }
        }
    }

    @IsTest
    static void aVolunteerCannotOpenOrSubmitSomeoneElsesQuiz() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_Course__c course = quizCourse(60, null);
            enrolledAs(people[0].Id, course.Id, 'Enrolled');
            PW_Course_Enrollment__c ben = enrolledAs(people[1].Id, course.Id, 'Enrolled');
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            PW_Identity ana = signedIn(people[0].Id);
            PW_QuizSubmissionDto allRight = answers(ben.Id, 3);
            try {
                service.getQuiz(ana, ben.Id);
                Assert.fail('Ana should not open Ben\'s quiz');
            } catch (Exception error) {
                assertRefused(PW_TrainingCoursesService.LABEL_NOT_FOUND, error);
            }
            try {
                service.submitQuiz(ana, allRight);
                Assert.fail('Ana should not submit Ben\'s quiz');
            } catch (Exception error) {
                assertRefused(PW_TrainingCoursesService.LABEL_NOT_FOUND, error);
            }
            try {
                service.getQuiz(ana, course.Id);
                Assert.fail('A course Id is not an enrollment');
            } catch (Exception error) {
                assertRefused(PW_TrainingCoursesService.LABEL_NOT_FOUND, error);
            }
            Assert.areEqual('Enrolled', reload(ben.Id).PW_Status__c, 'Ben\'s enrollment should be unchanged');
            Assert.areEqual(0, credentialCount(), 'Nobody should get a credential');
        }
    }

    @IsTest
    static void portalOperationsRefuseAMissingOrKioskIdentity() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, null);
            PW_Course_Enrollment__c enrolled = enrolledAs(ana.Id, course.Id, 'Enrolled');
            PW_QuizSubmissionDto allRight = answers(enrolled.Id, 3);
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            for (
                PW_Identity identity : new List<PW_Identity>{
                    null,
                    new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null)
                }
            ) {
                Integer queriesBefore = Limits.getQueries();
                for (Integer call = 0; call < 3; call++) {
                    try {
                        if (call == 0) {
                            service.listMyCourses(identity);
                        } else if (call == 1) {
                            service.getQuiz(identity, enrolled.Id);
                        } else {
                            service.submitQuiz(identity, allRight);
                        }
                        Assert.fail('A missing or kiosk identity should be refused');
                    } catch (Exception error) {
                        assertRefused(PW_Exception.LABEL_NOT_AUTHORIZED, error);
                    }
                }
                Assert.areEqual(queriesBefore, Limits.getQueries(), 'No query should run before the identity check');
            }
            Assert.areEqual(0, reload(enrolled.Id).PW_Attempts__c, 'Ana\'s enrollment should be unchanged');
        }
    }

    @IsTest
    static void submitQuizPassCreatesACredentialWithItsExpiry() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, 12);
            PW_Course_Enrollment__c enrolled = enrolledAs(ana.Id, course.Id, 'Enrolled');
            PW_QuizSubmissionDto twoRight = answers(enrolled.Id, 2);

            Test.startTest();
            PW_QuizResultDto quizResult = new PW_TrainingCoursesService().submitQuiz(signedIn(ana.Id), twoRight);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(quizResult.passed, '2 of 3 right passes at 60');
            Assert.areEqual(67, quizResult.score, '2 of 3 right scores 67');
            Assert.areEqual(Date.today().addMonths(12), quizResult.expiresOn, 'The credential lasts 12 months');
            Assert.isTrue(queries <= 3 && statements <= 2, 'submitQuiz should stay within 3 SOQL and 2 DML');
            PW_Course_Enrollment__c saved = reload(enrolled.Id);
            Assert.areEqual('Passed', saved.PW_Status__c, 'The enrollment is Passed');
            Assert.areEqual(1, saved.PW_Attempts__c, 'One try was used');
            Assert.areEqual(Date.today(), saved.PW_Completed_On__c, 'The course was completed today');
            Assert.areEqual(
                quizResult.credentialId,
                saved.PW_Qualification__c,
                'The enrollment points to the credential'
            );
            PW_Qualification__c credential = [
                SELECT PW_Contact__c, PW_Qualification_Name__c, PW_Status__c, PW_Expires_On__c
                FROM PW_Qualification__c
                WHERE Id = :quizResult.credentialId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(ana.Id, credential.PW_Contact__c, 'The credential is Ana\'s');
            Assert.areEqual(
                'Safe Lifting',
                credential.PW_Qualification_Name__c,
                'The credential is named for the course'
            );
            Assert.areEqual('Valid', credential.PW_Status__c, 'The credential is Valid');
        }
    }

    @IsTest
    static void aFailedQuizMakesNoCredentialAndCanBeTriedAgain() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, null);
            PW_Course_Enrollment__c enrolled = enrolledAs(ana.Id, course.Id, 'Enrolled');
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();

            PW_QuizResultDto quizResult = service.submitQuiz(signedIn(ana.Id), answers(enrolled.Id, 1));

            Assert.isFalse(quizResult.passed, '1 of 3 right fails at 60');
            Assert.areEqual(33, quizResult.score, '1 of 3 right scores 33');
            Assert.isNull(quizResult.credentialId, 'A fail makes no credential');
            PW_Course_Enrollment__c saved = reload(enrolled.Id);
            Assert.areEqual('Failed', saved.PW_Status__c, 'The enrollment is Failed');
            Assert.areEqual(1, saved.PW_Attempts__c, 'One try was used');
            Assert.areEqual(0, credentialCount(), 'Ana has no credential');
            Assert.areEqual(3, service.getQuiz(signedIn(ana.Id), enrolled.Id).size(), 'Ana can still open the quiz');
        }
    }

    @IsTest
    static void submitQuizRefusesMissingAnswersAndClosedQuizzes() {
        System.runAs(runner()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = quizCourse(60, null);
            PW_Course_Enrollment__c enrolled = enrolledAs(ana.Id, course.Id, 'Enrolled');
            Integer tries = PW_TrainingCoursesSystem.quizTries();
            PW_Course_Enrollment__c usedUp = usedUp(ana.Id, course.Id);
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            PW_QuizSubmissionDto twoOfThree = answers(enrolled.Id, 3);
            twoOfThree.questionIds.remove(2);
            twoOfThree.answerIndexes.remove(2);
            PW_QuizSubmissionDto uneven = answers(enrolled.Id, 3);
            uneven.answerIndexes.remove(0);
            PW_QuizSubmissionDto outOfRange = answers(enrolled.Id, 3);
            outOfRange.answerIndexes[0] = 7;
            for (PW_QuizSubmissionDto submission : new List<PW_QuizSubmissionDto>{ twoOfThree, uneven, outOfRange }) {
                try {
                    service.submitQuiz(signedIn(ana.Id), submission);
                    Assert.fail('A missing answer should be refused');
                } catch (Exception error) {
                    assertRefused('PW_Error_Trn_Answers_Missing', error);
                }
            }
            PW_QuizSubmissionDto extra = answers(enrolled.Id, 3);
            extra.questionIds.add(enrolled.Id);
            extra.answerIndexes.add(0);
            Map<String, PW_QuizSubmissionDto> refusals = new Map<String, PW_QuizSubmissionDto>{
                'PW_Error_Trn_Quiz_Closed' => answers(usedUp.Id, 3),
                PW_Exception.LABEL_VALIDATION => extra
            };
            for (String labelKey : refusals.keySet()) {
                try {
                    service.submitQuiz(signedIn(ana.Id), refusals.get(labelKey));
                    Assert.fail('The submission should be refused with ' + labelKey);
                } catch (Exception error) {
                    assertRefused(labelKey, error);
                }
            }
            try {
                service.submitQuiz(signedIn(ana.Id), null);
                Assert.fail('No submission should be refused');
            } catch (Exception error) {
                assertRefused(PW_Exception.LABEL_VALIDATION, error);
            }
            Assert.areEqual(0, reload(enrolled.Id).PW_Attempts__c, 'The enrollment should be unchanged');
            Assert.areEqual(tries, reload(usedUp.Id).PW_Attempts__c, 'The used-up enrollment should keep its attempts');
            Assert.areEqual(0, credentialCount(), 'No credential should be made');
        }
    }

    @IsTest
    static void saveFailuresGetPlainLabelKeys() {
        System.runAs(runner()) {
            List<PW_Course__c> courses = PW_TestDataFactoryTraining.course().insertMany(2);
            delete as system courses[0];
            courses[1].PW_Minimum_Score__c = 1000000;
            List<Database.SaveResult> saved = Database.update(courses, false, AccessLevel.SYSTEM_MODE);
            Map<Id, String> failureOf = PW_TrainingCoursesSystem.failuresOf(
                saved,
                new List<Id>{ courses[0].Id, courses[1].Id }
            );
            Assert.areEqual('PW_Error_Not_Found', failureOf.get(courses[0].Id), 'A deleted record is not found');
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                failureOf.get(courses[1].Id),
                'A bad value is a validation error'
            );
            Assert.isTrue(PW_TrainingCoursesSystem.quizTries() >= 1, 'There is always at least one try');
        }
    }
}
