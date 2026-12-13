/**
 * Tests for the Courses part of the Training service (TRN-001, TRN-007): saving courses and
 * quizzes, listing them and their rosters, enrolling people, recording in-person results, giving more quiz tries, and the
 * portal quiz.
 */
@IsTest(testFor='ApexClass:PW_TrainingCoursesService')
private class PW_TrainingCoursesServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_QuizQuestionDraftDto question(String prompt, List<String> options, Integer correctIndex) {
        PW_QuizQuestionDraftDto draft = new PW_QuizQuestionDraftDto();
        draft.prompt = prompt;
        draft.options = options;
        draft.correctIndex = correctIndex;
        return draft;
    }

    private static PW_CourseDraftDto safeLifting() {
        PW_CourseDraftDto draft = new PW_CourseDraftDto();
        draft.name = 'Safe Lifting';
        draft.delivery = 'Video';
        draft.contentUrl = 'https://example.org/safe-lifting';
        draft.passingScore = 80;
        draft.validForMonths = 12;
        draft.questions = new List<PW_QuizQuestionDraftDto>{
            question('Bend at the...', new List<String>{ 'Knees', 'Waist' }, 0),
            question('Heavy boxes need...', new List<String>{ 'One person', 'Two people' }, 1),
            question('Before you lift, you...', new List<String>{ 'Check the path', 'Run' }, 0)
        };
        return draft;
    }

    // A course with three questions whose right choice is always the first option.
    private static PW_Course__c quizCourse(Integer passingScore, Integer validForMonths) {
        PW_Course__c course = PW_TestDataFactoryTraining.course()
            .put('Name', 'Safe Lifting')
            .put('PW_Minimum_Score__c', passingScore)
            .put('PW_Valid_For_Months__c', validForMonths)
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer order = 1; order <= 3; order++) {
            rows.add(new Map<SObjectField, Object>{ PW_Quiz_Question__c.PW_Order__c => order });
        }
        PW_TestDataFactoryTraining.quizQuestion().withCourse(course.Id).insertRows(rows);
        return course;
    }

    private static PW_Course_Enrollment__c enrollment(Id contactId, Id courseId, String status) {
        return PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(contactId)
            .withCourse(courseId)
            .withStatus(status)
            .insertOne();
    }

    private static PW_Course_Enrollment__c reload(Id enrollmentId) {
        return [
            SELECT PW_Status__c, PW_Score__c, PW_Attempts__c, PW_Completed_On__c, PW_Expires_On__c, PW_Qualification__c
            FROM PW_Course_Enrollment__c
            WHERE Id = :enrollmentId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer credentialCount() {
        return [SELECT COUNT() FROM PW_Qualification__c WITH SYSTEM_MODE LIMIT 10000];
    }

    /** Records every templated send instead of sending it. */
    private class MessagingDouble implements PW_IMessagingSendsService {
        public List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends for the test to check.
         * @param sends the emails the service queued
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    /** Calls a service operation and answers the label key it was refused with, or null. */
    private class Refusal {
        private final PW_TrainingCoursesService service = new PW_TrainingCoursesService();

        String ofSave(PW_CourseDraftDto draft) {
            try {
                service.saveCourse(draft);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofEnroll(Id courseId, List<Id> contactIds) {
            try {
                service.enrollInCourse(courseId, contactIds);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofRecord(List<PW_CourseResultInputDto> results) {
            try {
                service.recordCourseResults(results);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofRoster(Id courseId) {
            try {
                service.listCourseRoster(courseId);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofGrant(List<Id> enrollmentIds) {
            try {
                service.grantQuizTries(enrollmentIds);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }
    }

    private static MessagingDouble useMessagingDouble() {
        MessagingDouble messaging = new MessagingDouble();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', messaging);
        return messaging;
    }

    // saveCourse --------------------------------------------------------------------------------

    @IsTest
    static void saveCourseSavesTheCourseAndItsQuestions() {
        System.runAs(coordinator()) {
            Test.startTest();
            PW_CourseViewDto view = new PW_TrainingCoursesService().saveCourse(safeLifting());
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(3, view.questionCount, 'The answer should count 3 questions');
            Assert.areEqual(0, view.enrolled, 'Nobody is enrolled yet');
            Assert.areEqual(0, view.passed, 'Nobody passed yet');
            Assert.isTrue(view.active, 'Save is Publish: the course should be Active');
            Assert.isTrue(queries <= 3, 'saveCourse should stay within 3 SOQL');
            Assert.isTrue(statements <= 3, 'saveCourse should stay within 3 DML');
        }
        PW_Course__c saved = [
            SELECT Name, PW_Delivery__c, PW_Content_Link__c, PW_Minimum_Score__c, PW_Valid_For_Months__c, PW_Active__c
            FROM PW_Course__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Video', saved.PW_Delivery__c, 'The delivery should be saved');
        Assert.areEqual(80, saved.PW_Minimum_Score__c, 'The passing score should be saved');
        Assert.areEqual(12, saved.PW_Valid_For_Months__c, 'Valid For should be saved');
        List<PW_Quiz_Question__c> questions = [
            SELECT PW_Prompt__c, PW_Choices__c, PW_Right_Choice__c, PW_Order__c
            FROM PW_Quiz_Question__c
            WITH SYSTEM_MODE
            ORDER BY PW_Order__c
        ];
        Assert.areEqual(3, questions.size(), 'Three questions should be saved');
        Assert.areEqual('Knees\nWaist', questions[0].PW_Choices__c, 'The options should be one per line');
        Assert.areEqual(1, questions[0].PW_Right_Choice__c, 'The right choice should count from 1');
        Assert.areEqual(2, questions[1].PW_Right_Choice__c, 'The second question should keep its right choice');
        Assert.areEqual(3, questions[2].PW_Order__c, 'The questions should keep their order');
    }

    @IsTest
    static void savingACourseAgainReplacesItsQuestions() {
        System.runAs(coordinator()) {
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            PW_CourseViewDto first = service.saveCourse(safeLifting());
            PW_Quiz_Question__c kept = [
                SELECT Id
                FROM PW_Quiz_Question__c
                WITH SYSTEM_MODE
                ORDER BY PW_Order__c
                LIMIT 1
            ];
            PW_CourseDraftDto again = safeLifting();
            again.courseId = first.courseId;
            again.questions.remove(2);
            again.questions[0].questionId = kept.Id;
            again.questions[0].prompt = 'Lift with your...';

            Test.startTest();
            PW_CourseViewDto second = service.saveCourse(again);
            Test.stopTest();

            Assert.areEqual(first.courseId, second.courseId, 'The same course should be saved');
            Assert.areEqual(2, second.questionCount, 'The answer should count 2 questions');
        }
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Quiz_Question__c WITH SYSTEM_MODE],
            'Exactly 2 questions should be left'
        );
        Assert.areEqual(
            'Lift with your...',
            [SELECT PW_Prompt__c FROM PW_Quiz_Question__c WITH SYSTEM_MODE ORDER BY PW_Order__c LIMIT 1].PW_Prompt__c,
            'The kept question should be updated'
        );
    }

    @IsTest
    static void saveCourseRefusesBadDrafts() {
        PW_CourseDraftDto quizOnly = safeLifting();
        quizOnly.delivery = 'Quiz Only';
        quizOnly.questions = new List<PW_QuizQuestionDraftDto>();
        PW_CourseDraftDto noScore = safeLifting();
        noScore.passingScore = null;
        PW_CourseDraftDto blankName = safeLifting();
        blankName.name = ' ';
        PW_CourseDraftDto badAnswer = safeLifting();
        badAnswer.questions[0].correctIndex = 5;
        PW_CourseDraftDto badLink = safeLifting();
        badLink.contentUrl = 'javascript:alert(1)';
        PW_CourseDraftDto badDelivery = safeLifting();
        badDelivery.delivery = 'Podcast';
        PW_CourseDraftDto oneOption = safeLifting();
        oneOption.questions[1].options = new List<String>{ 'Only' };
        Map<String, List<PW_CourseDraftDto>> refusals = new Map<String, List<PW_CourseDraftDto>>{
            'PW_Error_Trn_No_Questions' => new List<PW_CourseDraftDto>{ quizOnly },
            'PW_Error_Trn_No_Min_Score' => new List<PW_CourseDraftDto>{ noScore },
            PW_Exception.LABEL_VALIDATION => new List<PW_CourseDraftDto>{
                null,
                blankName,
                badAnswer,
                badLink,
                badDelivery,
                oneOption
            }
        };
        System.runAs(coordinator()) {
            Refusal refusal = new Refusal();
            for (String labelKey : refusals.keySet()) {
                for (PW_CourseDraftDto draft : refusals.get(labelKey)) {
                    Assert.areEqual(labelKey, refusal.ofSave(draft), 'The draft should be refused with ' + labelKey);
                }
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Course__c WITH SYSTEM_MODE], 'No course should be saved');
    }

    @IsTest
    static void saveCourseChangesNothingForAUserWithoutAPortwoodPermissionSet() {
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                new Refusal().ofSave(safeLifting()),
                'A user without Portwood access should be refused'
            );
            Assert.areEqual(0, new PW_TrainingCoursesService().listCourses().size(), 'The user should see no courses');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Course__c WITH SYSTEM_MODE], 'No course should be saved');
    }

    // listCourses -------------------------------------------------------------------------------

    @IsTest
    static void listCoursesCountsEnrollments() {
        System.runAs(coordinator()) {
            PW_Course__c lifting = quizCourse(80, null);
            PW_TestDataFactoryTraining.course()
                .put('Name', 'Food Handling')
                .put('PW_Delivery__c', 'In Person')
                .insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(5);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 5; index++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Course_Enrollment__c.PW_Contact__c => people[index].Id,
                        PW_Course_Enrollment__c.PW_Status__c => index < 2 ? 'Passed' : 'Enrolled'
                    }
                );
            }
            PW_TestDataFactoryTraining.courseEnrollment().withCourse(lifting.Id).insertRows(rows);

            Test.startTest();
            List<PW_CourseViewDto> views = new PW_TrainingCoursesService().listCourses();
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Both courses should be listed');
            Assert.areEqual('Food Handling', views[0].name, 'Courses should be listed by name');
            Assert.areEqual('In Person', views[0].delivery, 'The delivery should be shown');
            Assert.areEqual(
                0,
                views[0].questionCount + views[0].enrolled + views[0].passed,
                'Food Handling has nothing yet'
            );
            Assert.areEqual(3, views[1].questionCount, 'Safe Lifting has 3 questions');
            Assert.areEqual(5, views[1].enrolled, 'Safe Lifting has 5 enrollments');
            Assert.areEqual(2, views[1].passed, 'Safe Lifting has 2 passes');
            Assert.isTrue(queries <= 2, 'listCourses should stay within 2 SOQL, used ' + queries);
        }
    }

    // enrollInCourse ----------------------------------------------------------------------------

    @IsTest
    static void enrollInCourseEnrollsAndEmailsEachPerson() {
        MessagingDouble messaging = useMessagingDouble();
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().put('Name', 'Safe Lifting').insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(2);

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService()
                .enrollInCourse(course.Id, new List<Id>{ people[0].Id, people[1].Id });
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'One result per person');
            Assert.isTrue(results[0].success, 'The first should be enrolled');
            Assert.isTrue(results[1].success, 'The second should be enrolled');
        }
        List<PW_Course_Enrollment__c> saved = [
            SELECT PW_Status__c, PW_Attempts__c
            FROM PW_Course_Enrollment__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(2, saved.size(), 'Two enrollments should be made');
        Assert.areEqual('Enrolled', saved[0].PW_Status__c, 'The enrollment should be Enrolled');
        Assert.isNull(saved[0].PW_Attempts__c, 'No quiz has been taken');
        Assert.areEqual(2, messaging.sent.size(), 'One email per person should be queued');
        Assert.areEqual('PW_Course_Enrollment', messaging.sent[0].templateKey, 'The enrollment email should be sent');
        Assert.areEqual(
            'Safe Lifting',
            messaging.sent[0].mergeValues.get('courseName'),
            'The email should name the course'
        );
        Assert.isTrue(
            messaging.sent[0].mergeValues.containsKey('courseLink'),
            'The email should carry the course link'
        );
    }

    @IsTest
    static void enrollingSomeoneAlreadyEnrolledMakesNoSecondEnrollment() {
        MessagingDouble messaging = useMessagingDouble();
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            PW_Course_Enrollment__c existing = enrollment(ana.Id, course.Id, 'Enrolled');

            List<PW_RecordResultDto> results = new PW_TrainingCoursesService()
                .enrollInCourse(course.Id, new List<Id>{ ana.Id });

            Assert.areEqual(existing.Id, results[0].recordId, 'The answer should point to the existing enrollment');
            Assert.isTrue(results[0].success, 'Already enrolled counts as done');
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WITH SYSTEM_MODE],
            'Ana should still have one enrollment'
        );
        Assert.areEqual(0, messaging.sent.size(), 'No second email should be queued');
    }

    @IsTest
    static void enrollInCourseRefusesAMissingCourseAndTooMany() {
        MessagingDouble messaging = useMessagingDouble();
        System.runAs(coordinator()) {
            PW_Course__c gone = PW_TestDataFactoryTraining.course().insertOne();
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            delete as system gone;
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            Refusal refusal = new Refusal();
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal.ofEnroll(gone.Id, new List<Id>{ ana.Id }),
                'A deleted course should be refused'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal.ofEnroll(ana.Id, new List<Id>{ ana.Id }),
                'A Contact Id is not a course'
            );
            List<Id> tooMany = new List<Id>();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(ana.Id);
            }
            Assert.areEqual('PW_Error_Too_Many', refusal.ofEnroll(gone.Id, tooMany), '201 people should be refused');
            List<PW_RecordResultDto> none = service.enrollInCourse(gone.Id, null);
            Assert.areEqual(0, none.size(), 'No people means no results');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WITH SYSTEM_MODE],
            'No enrollment should be made'
        );
        Assert.areEqual(0, messaging.sent.size(), 'No email should be queued');
    }

    @IsTest
    static void enrollInCourseAnswersNotFoundForABadPerson() {
        useMessagingDouble();
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService()
                .enrollInCourse(course.Id, new List<Id>{ course.Id, null });
            Assert.isFalse(results[0].success, 'A course Id is not a person');
            Assert.areEqual('PW_Error_Not_Found', results[0].errorKey, 'The result should say not found');
            Assert.areEqual('PW_Error_Not_Found', results[1].errorKey, 'A blank Id should say not found');
        }
    }

    @IsTest
    static void enrollTwoHundredPeopleInOneCall() {
        MessagingDouble messaging = useMessagingDouble();
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            List<Id> people = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(200)).keySet());

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService().enrollInCourse(course.Id, people);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per person');
            Assert.isTrue(queries <= 3, 'enrollInCourse should stay within 3 SOQL, used ' + queries);
            Assert.isTrue(statements <= 2, 'enrollInCourse should stay within 2 DML, used ' + statements);
            Assert.isTrue(cpu <= 1500, 'enrollInCourse should stay within 1500 ms CPU, used ' + cpu);
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Enrolled' WITH SYSTEM_MODE],
            'Everyone should be enrolled'
        );
        Assert.areEqual(200, messaging.sent.size(), '200 emails should be queued');
    }

    // recordCourseResults -----------------------------------------------------------------------

    private static PW_CourseResultInputDto courseResult(Id enrollmentId, String status, Integer score) {
        PW_CourseResultInputDto input = new PW_CourseResultInputDto();
        input.enrollmentId = enrollmentId;
        input.status = status;
        input.score = score;
        input.completedOn = Date.today();
        return input;
    }

    @IsTest
    static void recordCourseResultsCreatesACredentialForAPass() {
        Id anaEnrollment;
        Id benEnrollment;
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course()
                .put('Name', 'First Aid Basics')
                .put('PW_Delivery__c', 'In Person')
                .put('PW_Minimum_Score__c', 70)
                .put('PW_Valid_For_Months__c', 24)
                .insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            anaEnrollment = enrollment(people[0].Id, course.Id, 'Enrolled').Id;
            benEnrollment = enrollment(people[1].Id, course.Id, 'Enrolled').Id;

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService()
                .recordCourseResults(
                    new List<PW_CourseResultInputDto>{
                        courseResult(anaEnrollment, 'Passed', 90),
                        courseResult(benEnrollment, 'Failed', 50)
                    }
                );
            Test.stopTest();

            Assert.isTrue(results[0].success, 'The pass should be recorded');
            Assert.isTrue(results[1].success, 'The fail should be recorded');
        }
        PW_Course_Enrollment__c ana = reload(anaEnrollment);
        Assert.areEqual('Passed', ana.PW_Status__c, 'Ana passed');
        Assert.areEqual(90, ana.PW_Score__c, 'Ana scored 90');
        Assert.areEqual(Date.today().addMonths(24), ana.PW_Expires_On__c, 'Ana\'s course lasts 24 months');
        PW_Qualification__c credential = [
            SELECT PW_Qualification_Type__c, PW_Qualification_Name__c, PW_Status__c, PW_Issued_On__c, PW_Expires_On__c
            FROM PW_Qualification__c
            WHERE Id = :ana.PW_Qualification__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Training', credential.PW_Qualification_Type__c, 'The credential is a Training credential');
        Assert.areEqual(
            'First Aid Basics',
            credential.PW_Qualification_Name__c,
            'The credential is named for the course'
        );
        Assert.areEqual('Valid', credential.PW_Status__c, 'The credential is Valid');
        Assert.areEqual(Date.today(), credential.PW_Issued_On__c, 'The credential was issued today');
        PW_Course_Enrollment__c ben = reload(benEnrollment);
        Assert.areEqual('Failed', ben.PW_Status__c, 'Ben failed');
        Assert.isNull(ben.PW_Qualification__c, 'Ben has no credential');
        Assert.areEqual(1, credentialCount(), 'Only Ana has a credential');
    }

    @IsTest
    static void recordCourseResultsRefusesBadInput() {
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            PW_Course_Enrollment__c ana = enrollment(PW_TestDataFactory.createContacts(1)[0].Id, course.Id, 'Enrolled');
            PW_CourseResultInputDto noDate = courseResult(ana.Id, 'Passed', 90);
            noDate.completedOn = null;
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            Refusal refusal = new Refusal();
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                refusal.ofRecord(new List<PW_CourseResultInputDto>{ noDate }),
                'A result with no completion date should be refused'
            );
            List<PW_CourseResultInputDto> tooMany = new List<PW_CourseResultInputDto>();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(courseResult(ana.Id, 'Passed', 90));
            }
            Assert.areEqual('PW_Error_Too_Many', refusal.ofRecord(tooMany), '201 results should be refused');
            List<PW_RecordResultDto> missing = service.recordCourseResults(
                new List<PW_CourseResultInputDto>{ courseResult(ana.PW_Contact__c, 'Passed', 90) }
            );
            Assert.areEqual('PW_Error_Not_Found', missing[0].errorKey, 'An unknown enrollment should be not found');
        }
        Assert.areEqual(0, credentialCount(), 'No credential should be made');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Enrolled' WITH SYSTEM_MODE],
            'Ana should still be Enrolled'
        );
    }

    @IsTest
    static void recordTwoHundredPassesInOneCall() {
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().put('PW_Valid_For_Months__c', 24).insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : people) {
                rows.add(new Map<SObjectField, Object>{ PW_Course_Enrollment__c.PW_Contact__c => person.Id });
            }
            List<PW_CourseResultInputDto> inputs = new List<PW_CourseResultInputDto>();
            for (
                PW_Course_Enrollment__c enrolled : PW_TestDataFactoryTraining.courseEnrollment()
                    .withCourse(course.Id)
                    .insertRows(rows)
            ) {
                inputs.add(courseResult(enrolled.Id, 'Passed', 85));
            }

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService().recordCourseResults(inputs);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per enrollment');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Every pass should be recorded: ' + result.errorKey);
            }
            Assert.isTrue(queries <= 3, 'recordCourseResults should stay within 3 SOQL, used ' + queries);
            Assert.isTrue(statements <= 2, 'recordCourseResults should stay within 2 DML, used ' + statements);
            Assert.isTrue(cpu <= 1500, 'recordCourseResults should stay within 1500 ms CPU, used ' + cpu);
        }
        Assert.areEqual(200, credentialCount(), 'Each person should have one credential');
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Passed' WITH SYSTEM_MODE],
            'Everyone passed'
        );
    }

    // listCourseRoster ---------------------------------------------------------------------------

    @IsTest
    static void rosterListsEveryoneByNameWithTheirProgress() {
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            PW_Course__c other = PW_TestDataFactoryTraining.course().insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{ Contact.FirstName => 'Cy', Contact.LastName => 'Ruiz' },
                    new Map<SObjectField, Object>{ Contact.FirstName => 'Ben', Contact.LastName => 'Cole' },
                    new Map<SObjectField, Object>{ Contact.FirstName => 'Ada', Contact.LastName => 'Avila' }
                }
            );
            PW_TestDataFactoryTraining.courseEnrollment()
                .withCourse(course.Id)
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Course_Enrollment__c.PW_Contact__c => people[0].Id,
                            PW_Course_Enrollment__c.PW_Status__c => 'Passed',
                            PW_Course_Enrollment__c.PW_Score__c => 90,
                            PW_Course_Enrollment__c.PW_Attempts__c => 1,
                            PW_Course_Enrollment__c.PW_Completed_On__c => Date.today()
                        },
                        new Map<SObjectField, Object>{
                            PW_Course_Enrollment__c.PW_Contact__c => people[1].Id,
                            PW_Course_Enrollment__c.PW_Status__c => 'Failed',
                            PW_Course_Enrollment__c.PW_Score__c => 40,
                            PW_Course_Enrollment__c.PW_Attempts__c => 2,
                            PW_Course_Enrollment__c.PW_Completed_On__c => Date.today()
                        },
                        new Map<SObjectField, Object>{
                            PW_Course_Enrollment__c.PW_Contact__c => people[2].Id,
                            PW_Course_Enrollment__c.PW_Status__c => 'Enrolled',
                            PW_Course_Enrollment__c.PW_Attempts__c => null
                        }
                    }
                );
            enrollment(people[0].Id, other.Id, 'Enrolled');

            Test.startTest();
            List<PW_CourseEnrollmentViewDto> roster = new PW_TrainingCoursesService().listCourseRoster(course.Id);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(3, roster.size(), 'Only this course\'s three people');
            Assert.areEqual('Ada Avila', roster[0].name, 'Sorted by name: Ada first');
            Assert.areEqual('Ben Cole', roster[1].name, 'Sorted by name: Ben second');
            Assert.areEqual('Cy Ruiz', roster[2].name, 'Sorted by name: Cy last');
            Assert.areEqual(0, roster[0].attempts, 'No attempts yet reads as 0');
            Assert.isNull(roster[0].score, 'Ada has no score yet');
            Assert.isNull(roster[1].passedOn, 'Ben did not pass, so he has no passed day');
            Assert.areEqual(2, roster[1].attempts, 'Ben tried twice');
            Assert.areEqual(people[0].Id, roster[2].contactId, 'The roster names the person');
            Assert.areEqual('Passed', roster[2].status, 'Cy passed');
            Assert.areEqual(90, roster[2].score, 'Cy scored 90');
            Assert.areEqual(Date.today(), roster[2].passedOn, 'Cy passed today');
            Assert.isTrue(queries <= 2, 'listCourseRoster should stay within 2 SOQL, used ' + queries);
        }
    }

    @IsTest
    static void rosterAnswersTheFirstTwoThousandByName() {
        System.runAs(coordinator()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : PW_TestDataFactory.createContacts(2001)) {
                rows.add(new Map<SObjectField, Object>{ PW_Course_Enrollment__c.PW_Contact__c => person.Id });
            }
            PW_TestDataFactoryTraining.courseEnrollment().withCourse(course.Id).insertRows(rows);

            Test.startTest();
            List<PW_CourseEnrollmentViewDto> roster = new PW_TrainingCoursesService().listCourseRoster(course.Id);
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(2000, roster.size(), 'The roster stops at 2,000');
            Assert.isTrue(queries <= 2, 'listCourseRoster should stay within 2 SOQL, used ' + queries);
            Assert.isTrue(cpu <= 1500, 'listCourseRoster should stay within 1500 ms CPU, used ' + cpu);
        }
    }

    @IsTest
    static void rosterRefusesACourseThatIsGone() {
        System.runAs(coordinator()) {
            PW_Course__c gone = PW_TestDataFactoryTraining.course().insertOne();
            delete as system gone;
            Assert.areEqual(
                PW_TrainingCoursesService.LABEL_NOT_FOUND,
                new Refusal().ofRoster(gone.Id),
                'A removed course is not found'
            );
        }
    }

    @IsTest
    static void rosterRefusesAUserWithoutAPortwoodPermissionSet() {
        PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
        enrollment(PW_TestDataFactory.createContacts(1)[0].Id, course.Id, 'Enrolled');
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                new Refusal().ofRoster(course.Id),
                'A user without Portwood access sees no enrollments'
            );
        }
    }

    // grantQuizTries ----------------------------------------------------------------------------

    @IsTest
    static void grantQuizTriesOpensTheQuizAgain() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        PW_Course__c course = quizCourse(60, null);
        Id enrollmentId;
        Id passedId;
        System.runAs(coordinator()) {
            enrollmentId = PW_TestDataFactoryTraining.courseEnrollment()
                .withContact(ana.Id)
                .withCourse(course.Id)
                .withStatus('Failed')
                .put('PW_Attempts__c', PW_TrainingCoursesSystem.quizTries())
                .insertOne()
                .Id;
            passedId = enrollment(ana.Id, course.Id, 'Passed').Id;

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCoursesService()
                .grantQuizTries(new List<Id>{ enrollmentId, passedId, ana.Id });
            Test.stopTest();

            Assert.isTrue(results[0].success, 'The failed enrollment should get more tries');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[1].errorKey, 'A passed enrollment is left alone');
            Assert.areEqual('PW_Error_Not_Found', results[2].errorKey, 'An unknown Id is not found');
        }
        PW_Course_Enrollment__c reset = reload(enrollmentId);
        Assert.areEqual('Enrolled', reset.PW_Status__c, 'The enrollment should be Enrolled again');
        Assert.areEqual(0, reset.PW_Attempts__c, 'Attempts should be back to 0');
        Assert.areEqual(
            3,
            new PW_TrainingCoursesService()
                .getQuiz(new PW_Identity(ana.Id, PW_Identity.MODE_MAGIC_LINK, null), enrollmentId)
                .size(),
            'Ana can open the quiz again'
        );
    }

    @IsTest
    static void grantQuizTriesForTwoHundredAndRefusesMore() {
        System.runAs(coordinator()) {
            List<Id> ids = new List<Id>(
                new Map<Id, PW_Course_Enrollment__c>(
                        PW_TestDataFactoryTraining.courseEnrollment()
                            .withStatus('Failed')
                            .put('PW_Attempts__c', 3)
                            .insertMany(200)
                    )
                    .keySet()
            );
            PW_TrainingCoursesService service = new PW_TrainingCoursesService();
            Test.startTest();
            List<PW_RecordResultDto> results = service.grantQuizTries(ids);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'One result per enrollment');
            Assert.isTrue(queries <= 1, 'grantQuizTries should stay within 1 SOQL');
            Assert.isTrue(statements <= 1, 'grantQuizTries should stay within 1 DML');
            ids.add(ids[0]);
            Assert.areEqual('PW_Error_Too_Many', new Refusal().ofGrant(ids), '201 enrollments should be refused');
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Attempts__c = 0 WITH SYSTEM_MODE],
            'All should be reset'
        );
    }
}
