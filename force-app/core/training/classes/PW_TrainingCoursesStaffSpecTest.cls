// TRN-006 catch-up for TRN-001, written apart from the code from score/contracts/training.yaml and the
// @card:TRN-001 staff scenarios in score/acceptance/trn.feature: saveCourse, listCourses, enrollInCourse,
// recordCourseResults, and grantQuizTries.
@IsTest(testFor='ApexClass:PW_TrainingCoursesService')
private class PW_TrainingCoursesStaffSpecTest {
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final String NO_QUESTIONS = 'PW_Error_Trn_No_Questions';
    private static final String NO_MIN_SCORE = 'PW_Error_Trn_No_Min_Score';
    private static final String TOO_MANY = 'PW_Error_Too_Many';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String ENROLLMENT_EMAIL = 'PW_Course_Enrollment';
    private static final Integer MANY = 200;

    /**
     * Stands in for Messaging.sendTemplated and records what would be sent.
     */
    private class RecordingSends implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends and answers success for each.
         * @param sends the sends
         * @return one successful result per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                sent.add(send);
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Sends nothing.
         * @param asOf ignored
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static RecordingSends recordSends() {
        RecordingSends sends = new RecordingSends();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static PW_ITrainingCoursesService service() {
        return PW_TrainingServices.courses();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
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

    private static PW_Course__c course(String name, String delivery, Integer validForMonths) {
        return PW_TestDataFactoryTraining.course()
            .put('Name', name)
            .put('PW_Delivery__c', delivery)
            .put('PW_Minimum_Score__c', 70)
            .put('PW_Valid_For_Months__c', validForMonths)
            .put('PW_Active__c', true)
            .insertOne();
    }

    private static List<PW_Course_Enrollment__c> enroll(Id courseId, List<Contact> people, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Course_Enrollment__c.PW_Course__c => courseId,
                    PW_Course_Enrollment__c.PW_Contact__c => person.Id,
                    PW_Course_Enrollment__c.PW_Status__c => status,
                    PW_Course_Enrollment__c.PW_Attempts__c => status == 'Failed' ? 3 : 0
                }
            );
        }
        return PW_TestDataFactoryTraining.courseEnrollment().insertRows(rows);
    }

    private static PW_CourseResultInputDto result(Id enrollmentId, String status, Integer score) {
        PW_CourseResultInputDto input = new PW_CourseResultInputDto();
        input.enrollmentId = enrollmentId;
        input.status = status;
        input.score = score;
        input.completedOn = Date.today();
        return input;
    }

    // The label key saveCourse refuses with, or null when it saves.
    private static String refusalOf(PW_CourseDraftDto draft) {
        try {
            service().saveCourse(draft);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    // The label key enrollInCourse refuses with, or null when it answers.
    private static String refusalOfEnroll(Id courseId, List<Id> contactIds) {
        try {
            service().enrollInCourse(courseId, contactIds);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    // The label key recordCourseResults refuses with, or null when it answers.
    private static String refusalOfResults(List<PW_CourseResultInputDto> results) {
        try {
            service().recordCourseResults(results);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer courseCount() {
        return [SELECT COUNT() FROM PW_Course__c LIMIT 1000];
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    // --- saveCourse ---------------------------------------------------------------------------------

    @IsTest
    static void saveACourseAndItsQuizQuestions() {
        PW_CourseViewDto view;
        Integer queries;
        Integer saves;
        System.runAs(coordinator()) {
            Test.startTest();
            view = service().saveCourse(safeLifting());
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 3, 'saveCourse should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 3, 'saveCourse should stay within 3 DML statements, used ' + saves);
        PW_Course__c saved = [
            SELECT Name, PW_Delivery__c, PW_Content_Link__c, PW_Minimum_Score__c, PW_Valid_For_Months__c, PW_Active__c
            FROM PW_Course__c
            LIMIT 1
        ];
        Assert.areEqual('Safe Lifting', saved.Name, 'Course name');
        Assert.areEqual('Video', saved.PW_Delivery__c, 'Delivery');
        Assert.areEqual('https://example.org/safe-lifting', saved.PW_Content_Link__c, 'Content link');
        Assert.areEqual(80, saved.PW_Minimum_Score__c, 'Passing Score');
        Assert.areEqual(12, saved.PW_Valid_For_Months__c, 'Valid For (Months)');
        Assert.isTrue(saved.PW_Active__c, 'Save is Publish: the course is Active');
        List<PW_Quiz_Question__c> questions = [
            SELECT PW_Prompt__c, PW_Choices__c, PW_Right_Choice__c, PW_Order__c
            FROM PW_Quiz_Question__c
            ORDER BY PW_Order__c ASC
        ];
        Assert.areEqual(3, questions.size(), 'Three quiz questions are saved');
        Assert.areEqual('Bend at the...', questions[0].PW_Prompt__c, 'Questions keep the order given');
        Assert.areEqual('Heavy boxes need...', questions[1].PW_Prompt__c, 'Questions keep the order given');
        Assert.areEqual('One person\nTwo people', questions[1].PW_Choices__c, 'Choices are one per line');
        Assert.areEqual(2, questions[1].PW_Right_Choice__c, 'Right Choice is the line number, starting at 1');
        Assert.areEqual(3, view.questionCount, 'questionCount');
        Assert.areEqual(0, view.enrolled, 'enrolled');
        Assert.areEqual(0, view.passed, 'passed');
        Assert.isTrue(view.active, 'active');
    }

    @IsTest
    static void savingACourseAgainReplacesItsQuestions() {
        PW_CourseViewDto view;
        Id courseId;
        System.runAs(coordinator()) {
            courseId = service().saveCourse(safeLifting()).courseId;
            PW_CourseDraftDto again = safeLifting();
            again.courseId = courseId;
            again.questions.remove(2);
            view = service().saveCourse(again);
        }
        Assert.areEqual(1, courseCount(), 'The same course is saved again');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Quiz_Question__c WHERE PW_Course__c = :courseId],
            'The course has exactly 2 questions'
        );
        Assert.areEqual(2, view.questionCount, 'questionCount');
    }

    @IsTest
    static void saveCourseRefusesABadCourse() {
        PW_CourseDraftDto noQuestions = safeLifting();
        noQuestions.name = 'Food Safety Quiz';
        noQuestions.delivery = 'Quiz Only';
        noQuestions.questions = new List<PW_QuizQuestionDraftDto>();
        PW_CourseDraftDto noPassingScore = safeLifting();
        noPassingScore.passingScore = null;
        PW_CourseDraftDto blankName = safeLifting();
        blankName.name = ' ';
        blankName.delivery = 'Reading';
        PW_CourseDraftDto badAnswer = safeLifting();
        badAnswer.questions = new List<PW_QuizQuestionDraftDto>{
            question('Bend at the...', new List<String>{ 'Knees', 'Waist' }, 5)
        };
        System.runAs(coordinator()) {
            Assert.areEqual(NO_QUESTIONS, refusalOf(noQuestions), 'A Quiz Only course needs a question');
            Assert.areEqual(NO_MIN_SCORE, refusalOf(noPassingScore), 'Quiz questions need a passing score');
            Assert.areEqual(VALIDATION, refusalOf(blankName), 'A course needs a name');
            Assert.areEqual(VALIDATION, refusalOf(badAnswer), 'The right answer must be one of the options');
        }
        Assert.areEqual(0, courseCount(), 'No Course is saved');
    }

    @IsTest
    static void saveCourseChangesNothingForAUserWithoutAPortwoodPermissionSet() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Boolean refused = false;
        System.runAs(nobody) {
            try {
                service().saveCourse(safeLifting());
            } catch (Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'The call is refused');
        Assert.areEqual(0, courseCount(), 'No Course is saved');
    }

    // --- listCourses --------------------------------------------------------------------------------

    @IsTest
    static void coursesWithEnrollmentCounts() {
        List<PW_CourseViewDto> views;
        Integer queries;
        System.runAs(coordinator()) {
            PW_Course__c lifting = course('Safe Lifting', 'Video', 12);
            PW_TestDataFactoryTraining.quizQuestion().withCourse(lifting.Id).insertMany(3);
            List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(5);
            enroll(lifting.Id, new List<Contact>{ people[0], people[1] }, 'Passed');
            enroll(lifting.Id, new List<Contact>{ people[2], people[3], people[4] }, 'Enrolled');
            course('Food Handling', 'In Person', 12);
            Test.startTest();
            views = service().listCourses();
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 2, 'listCourses should stay within 2 SOQL queries, used ' + queries);
        Assert.areEqual(2, views.size(), 'Two courses');
        Map<String, PW_CourseViewDto> byName = new Map<String, PW_CourseViewDto>();
        for (PW_CourseViewDto view : views) {
            byName.put(view.name, view);
        }
        Assert.areEqual(3, byName.get('Safe Lifting').questionCount, 'Safe Lifting questionCount');
        Assert.areEqual(5, byName.get('Safe Lifting').enrolled, 'Safe Lifting enrolled');
        Assert.areEqual(2, byName.get('Safe Lifting').passed, 'Safe Lifting passed');
        Assert.areEqual('In Person', byName.get('Food Handling').delivery, 'Food Handling delivery');
        Assert.areEqual(0, byName.get('Food Handling').questionCount, 'Food Handling questionCount');
        Assert.areEqual(0, byName.get('Food Handling').enrolled, 'Food Handling enrolled');
        Assert.areEqual(0, byName.get('Food Handling').passed, 'Food Handling passed');
    }

    // --- enrollInCourse -----------------------------------------------------------------------------

    @IsTest
    static void enrollVolunteersAndEmailThemTheLink() {
        RecordingSends sends = recordSends();
        List<PW_RecordResultDto> results;
        List<Contact> people;
        Id courseId;
        System.runAs(coordinator()) {
            courseId = course('Safe Lifting', 'Video', 12).Id;
            people = PW_TestDataFactoryPeople.contact().insertMany(2);
            results = service().enrollInCourse(courseId, idsOf(people));
        }
        List<PW_Course_Enrollment__c> saved = [
            SELECT PW_Contact__c, PW_Status__c, PW_Attempts__c
            FROM PW_Course_Enrollment__c
            WHERE PW_Course__c = :courseId
        ];
        Assert.areEqual(2, saved.size(), 'Each person has an enrollment');
        for (PW_Course_Enrollment__c enrollment : saved) {
            Assert.areEqual('Enrolled', enrollment.PW_Status__c, 'Status Enrolled');
            Assert.areEqual(0, enrollment.PW_Attempts__c ?? 0, 'Attempts 0');
        }
        Assert.areEqual(2, results.size(), 'Two results');
        Assert.isTrue(results[0].success && results[1].success, 'Both succeed');
        Set<Id> emailed = new Set<Id>();
        for (PW_TemplatedSendDto send : sends.sent) {
            Assert.areEqual(ENROLLMENT_EMAIL, send.templateKey, 'The Course enrollment email');
            emailed.add(send.contactId);
        }
        Assert.areEqual(new Set<Id>(idsOf(people)), emailed, 'Each person gets the email');
    }

    @IsTest
    static void enrollingSomeoneAlreadyEnrolledMakesNoSecondEnrollment() {
        RecordingSends sends = recordSends();
        Contact ana;
        Id courseId;
        System.runAs(coordinator()) {
            courseId = course('Safe Lifting', 'Video', 12).Id;
            ana = PW_TestDataFactoryPeople.contact().insertOne();
            enroll(courseId, new List<Contact>{ ana }, 'Enrolled');
            service().enrollInCourse(courseId, new List<Id>{ ana.Id });
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Contact__c = :ana.Id],
            'Ana still has one enrollment'
        );
        Assert.areEqual(0, sends.sent.size(), 'No second email is queued');
    }

    @IsTest
    static void enrollRefusesARemovedCourseAndMoreThan200People() {
        RecordingSends sends = recordSends();
        String removed;
        String tooMany;
        System.runAs(coordinator()) {
            PW_Course__c old = course('Old Course', 'Video', 12);
            Database.delete(old, AccessLevel.USER_MODE);
            List<Id> people = idsOf(PW_TestDataFactoryPeople.contact().insertMany(MANY + 1));
            removed = refusalOfEnroll(old.Id, new List<Id>{ people[0] });
            tooMany = refusalOfEnroll(course('Safe Lifting', 'Video', 12).Id, people);
        }
        Assert.areEqual(NOT_FOUND, removed, 'A removed course is not found');
        Assert.areEqual(TOO_MANY, tooMany, 'More than 200 people at once is refused');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Course_Enrollment__c LIMIT 1000], 'No enrollment is made');
        Assert.areEqual(0, sends.sent.size(), 'No email is queued');
    }

    @IsTest
    static void enrollTwoHundredVolunteersInOneCall() {
        RecordingSends sends = recordSends();
        List<PW_RecordResultDto> results;
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(coordinator()) {
            Id courseId = course('Safe Lifting', 'Video', 12).Id;
            List<Id> people = idsOf(PW_TestDataFactoryPeople.contact().insertMany(MANY));
            Test.startTest();
            Integer started = Limits.getCpuTime();
            results = service().enrollInCourse(courseId, people);
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY, results.size(), 'One result per person');
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Enrolled'],
            'Each person is Enrolled'
        );
        Assert.areEqual(MANY, sends.sent.size(), '200 emails are queued');
        Assert.isTrue(queries <= 3, 'enrollInCourse should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 2, 'enrollInCourse should stay within 2 DML statements, used ' + saves);
        Assert.isTrue(cpu <= 1500, 'enrollInCourse should stay within 1500 ms CPU, used ' + cpu);
    }

    // --- recordCourseResults ------------------------------------------------------------------------

    @IsTest
    static void recordInPersonResultsAndAPassCreatesTheCredential() {
        List<PW_RecordResultDto> results;
        List<PW_Course_Enrollment__c> enrollments;
        Id courseId;
        System.runAs(coordinator()) {
            courseId = course('First Aid Basics', 'In Person', 24).Id;
            enrollments = enroll(courseId, PW_TestDataFactoryPeople.contact().insertMany(2), 'Enrolled');
            results = service()
                .recordCourseResults(
                    new List<PW_CourseResultInputDto>{
                        result(enrollments[0].Id, 'Passed', 90),
                        result(enrollments[1].Id, 'Failed', 50)
                    }
                );
        }
        Date expires = Date.today().addMonths(24);
        Map<Id, PW_Course_Enrollment__c> saved = new Map<Id, PW_Course_Enrollment__c>(
            [
                SELECT
                    PW_Contact__c,
                    PW_Status__c,
                    PW_Score__c,
                    PW_Completed_On__c,
                    PW_Expires_On__c,
                    PW_Qualification__c
                FROM PW_Course_Enrollment__c
                WHERE PW_Course__c = :courseId
            ]
        );
        PW_Course_Enrollment__c ana = saved.get(enrollments[0].Id);
        Assert.areEqual('Passed', ana.PW_Status__c, 'Ana passed');
        Assert.areEqual(90, ana.PW_Score__c, 'Ana score');
        Assert.areEqual(Date.today(), ana.PW_Completed_On__c, 'Ana completed today');
        Assert.areEqual(expires, ana.PW_Expires_On__c, 'Ana expires in 24 months');
        PW_Qualification__c credential = [
            SELECT
                Id,
                PW_Qualification_Type__c,
                PW_Qualification_Name__c,
                PW_Status__c,
                PW_Issued_On__c,
                PW_Expires_On__c,
                PW_Course__c
            FROM PW_Qualification__c
            WHERE PW_Contact__c = :ana.PW_Contact__c
        ];
        Assert.areEqual('Training', credential.PW_Qualification_Type__c, 'Credential type');
        Assert.areEqual('First Aid Basics', credential.PW_Qualification_Name__c, 'Credential name');
        Assert.areEqual('Valid', credential.PW_Status__c, 'Credential status');
        Assert.areEqual(Date.today(), credential.PW_Issued_On__c, 'Issued today');
        Assert.areEqual(expires, credential.PW_Expires_On__c, 'Credential expiry');
        Assert.areEqual(courseId, credential.PW_Course__c, 'Credential course');
        Assert.areEqual(credential.Id, ana.PW_Qualification__c, 'The enrollment points to the credential');
        PW_Course_Enrollment__c ben = saved.get(enrollments[1].Id);
        Assert.areEqual('Failed', ben.PW_Status__c, 'Ben failed');
        Assert.areEqual(50, ben.PW_Score__c, 'Ben score');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Contact__c = :ben.PW_Contact__c],
            'Ben has no credential'
        );
        Assert.areEqual(2, results.size(), 'Two results');
        Assert.isTrue(results[0].success && results[1].success, 'Both succeed');
    }

    @IsTest
    static void recordResultsRefusesNoCompletionDateAndMoreThan200() {
        String noDate;
        String tooMany;
        System.runAs(coordinator()) {
            Id courseId = course('First Aid Basics', 'In Person', 24).Id;
            List<PW_Course_Enrollment__c> enrollments = enroll(
                courseId,
                PW_TestDataFactoryPeople.contact().insertMany(MANY + 1),
                'Enrolled'
            );
            PW_CourseResultInputDto undated = result(enrollments[0].Id, 'Passed', 90);
            undated.completedOn = null;
            noDate = refusalOfResults(new List<PW_CourseResultInputDto>{ undated });
            List<PW_CourseResultInputDto> all = new List<PW_CourseResultInputDto>();
            for (PW_Course_Enrollment__c enrollment : enrollments) {
                all.add(result(enrollment.Id, 'Passed', 90));
            }
            tooMany = refusalOfResults(all);
        }
        Assert.areEqual(VALIDATION, noDate, 'A result needs a completion date');
        Assert.areEqual(TOO_MANY, tooMany, 'More than 200 results at once is refused');
        Assert.areEqual(
            MANY + 1,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Enrolled'],
            'Every enrollment is still Enrolled'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Qualification__c LIMIT 1000], 'No credential is made');
    }

    @IsTest
    static void recordTwoHundredInPersonPassesInOneCall() {
        List<PW_RecordResultDto> results;
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(coordinator()) {
            Id courseId = course('First Aid Basics', 'In Person', 24).Id;
            List<PW_CourseResultInputDto> passes = new List<PW_CourseResultInputDto>();
            for (
                PW_Course_Enrollment__c enrollment : enroll(
                    courseId,
                    PW_TestDataFactoryPeople.contact().insertMany(MANY),
                    'Enrolled'
                )
            ) {
                passes.add(result(enrollment.Id, 'Passed', 85));
            }
            Test.startTest();
            Integer started = Limits.getCpuTime();
            results = service().recordCourseResults(passes);
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY, results.size(), 'One result per pass');
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Passed'],
            'All 200 passed'
        );
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Status__c = 'Valid'],
            'Each person has one Valid credential'
        );
        Assert.isTrue(queries <= 3, 'recordCourseResults should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 2, 'recordCourseResults should stay within 2 DML statements, used ' + saves);
        Assert.isTrue(cpu <= 1500, 'recordCourseResults should stay within 1500 ms CPU, used ' + cpu);
    }

    // --- grantQuizTries -----------------------------------------------------------------------------

    @IsTest
    static void aCoordinatorGivesMoreQuizTries() {
        List<PW_RecordResultDto> results;
        Id enrollmentId;
        System.runAs(coordinator()) {
            Id courseId = course('Safe Lifting', 'Video', 12).Id;
            enrollmentId = enroll(courseId, PW_TestDataFactoryPeople.contact().insertMany(1), 'Failed')[0].Id;
            results = service().grantQuizTries(new List<Id>{ enrollmentId });
        }
        PW_Course_Enrollment__c saved = [
            SELECT PW_Status__c, PW_Attempts__c
            FROM PW_Course_Enrollment__c
            WHERE Id = :enrollmentId
        ];
        Assert.areEqual('Enrolled', saved.PW_Status__c, 'Status Enrolled');
        Assert.areEqual(0, saved.PW_Attempts__c ?? 0, 'Attempts 0');
        Assert.areEqual(1, results.size(), 'One result');
        Assert.isTrue(results[0].success, 'It succeeds');
    }

    @IsTest
    static void grantTwoHundredTriesInOneCallAndRefuseMore() {
        List<Id> enrollmentIds;
        Integer queries;
        Integer saves;
        String tooMany;
        System.runAs(coordinator()) {
            Id courseId = course('Safe Lifting', 'Video', 12).Id;
            enrollmentIds = idsOf(enroll(courseId, PW_TestDataFactoryPeople.contact().insertMany(MANY + 1), 'Failed'));
            Id extra = enrollmentIds.remove(MANY);
            Test.startTest();
            service().grantQuizTries(enrollmentIds);
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
            enrollmentIds.add(extra);
            try {
                service().grantQuizTries(enrollmentIds);
            } catch (PW_Exception error) {
                tooMany = error.getLabelKey();
            }
        }
        Assert.isTrue(queries <= 1, 'grantQuizTries should stay within 1 SOQL query, used ' + queries);
        Assert.isTrue(saves <= 1, 'grantQuizTries should stay within 1 DML statement, used ' + saves);
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Enrolled'],
            '200 enrollments are open again'
        );
        Assert.areEqual(TOO_MANY, tooMany, 'More than 200 enrollments at once is refused');
    }
}
