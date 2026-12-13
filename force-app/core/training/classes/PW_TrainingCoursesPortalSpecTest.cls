// TRN-006 catch-up for TRN-001, written apart from the code from score/contracts/training.yaml and the
// @card:TRN-001 @guest scenarios in score/acceptance/trn.feature: listMyCourses, getQuiz, and
// submitQuiz, called the way the portal calls them, through PW_GuestTrainingResource.
@IsTest(testFor='ApexClass:PW_TrainingCoursesService, ApexClass:PW_TrainingCoursesSystem')
private class PW_TrainingCoursesPortalSpecTest {
    private static final String NOT_AUTHORIZED = 'PW_Error_Not_Authorized';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String QUIZ_CLOSED = 'PW_Error_Trn_Quiz_Closed';
    private static final String ANSWERS_MISSING = 'PW_Error_Trn_Answers_Missing';

    // One volunteer with a signed-in session and an enrollment in a course with quiz questions.
    private class Volunteer {
        Contact person;
        String session;
        PW_Course_Enrollment__c enrollment;
        List<PW_Quiz_Question__c> questions;
    }

    private static PW_Course__c course(String name, Integer passingScore, Integer validForMonths) {
        return PW_TestDataFactoryTraining.course()
            .put('Name', name)
            .put('PW_Delivery__c', 'Video')
            .put('PW_Minimum_Score__c', passingScore)
            .put('PW_Valid_For_Months__c', validForMonths)
            .put('PW_Active__c', true)
            .insertOne();
    }

    // Three questions; the right answer of each is the first choice (Right Choice 1, index 0).
    private static List<PW_Quiz_Question__c> questions(Id courseId) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 1; index <= 3; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Quiz_Question__c.PW_Course__c => courseId,
                    PW_Quiz_Question__c.PW_Prompt__c => 'Question ' + index,
                    PW_Quiz_Question__c.PW_Choices__c => 'Right\nWrong',
                    PW_Quiz_Question__c.PW_Right_Choice__c => 1,
                    PW_Quiz_Question__c.PW_Order__c => index
                }
            );
        }
        return PW_TestDataFactoryTraining.quizQuestion().insertRows(rows);
    }

    private static String signIn(Id contactId, String mode) {
        return signInWith(contactId, PW_Portal_Session__c.PW_Mode__c, mode);
    }

    // Saves a session for the Contact with one field set, and answers the value the portal sends.
    private static String signInWith(Id contactId, SObjectField field, Object value) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => contactId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue),
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK
        };
        row.put(field, value);
        PW_TestDataFactory.createPortalSessions(new List<Map<SObjectField, Object>>{ row });
        return sessionValue;
    }

    // The portal runs as the site guest user: no object access, only the PW_Guest Apex classes.
    private static User visitor() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Guest' });
    }

    private static Volunteer volunteer(PW_Course__c course, String status, Integer attempts) {
        Volunteer result = new Volunteer();
        result.person = PW_TestDataFactoryPeople.contact().insertOne();
        result.session = signIn(result.person.Id, PW_Identity.MODE_MAGIC_LINK);
        result.enrollment = PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(result.person.Id)
            .withCourse(course.Id)
            .withStatus(status)
            .put('PW_Attempts__c', attempts)
            .insertOne();
        result.questions = [
            SELECT Id
            FROM PW_Quiz_Question__c
            WHERE PW_Course__c = :course.Id
            ORDER BY PW_Order__c ASC
        ];
        return result;
    }

    private static RestResponse call(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/training/' + operation, body);
        PW_GuestTrainingResource.handle();
        return RestContext.response;
    }

    private static Object answer(RestResponse response) {
        return JSON.deserializeUntyped(response.responseBody.toString());
    }

    // A submission answering the first `rightCount` questions right and the rest wrong.
    private static Map<String, Object> submission(Volunteer who, Integer rightCount, Integer answered) {
        List<Id> questionIds = new List<Id>();
        List<Integer> answerIndexes = new List<Integer>();
        for (Integer index = 0; index < answered; index++) {
            questionIds.add(who.questions[index].Id);
            answerIndexes.add(index < rightCount ? 0 : 1);
        }
        return new Map<String, Object>{
            'session' => who.session,
            'submission' => new Map<String, Object>{
                'enrollmentId' => who.enrollment.Id,
                'questionIds' => questionIds,
                'answerIndexes' => answerIndexes
            }
        };
    }

    private static PW_Course_Enrollment__c reread(Id enrollmentId) {
        return [
            SELECT PW_Status__c, PW_Score__c, PW_Attempts__c, PW_Completed_On__c, PW_Expires_On__c, PW_Qualification__c
            FROM PW_Course_Enrollment__c
            WHERE Id = :enrollmentId
        ];
    }

    private static Integer credentialsOf(Id contactId) {
        return [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Contact__c = :contactId];
    }

    // --- listMyCourses ------------------------------------------------------------------------------

    @IsTest
    static void theSignedInVolunteersCourses() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        PW_Course__c food = course('Food Handling', 60, 12);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(ana.person.Id)
            .withCourse(food.Id)
            .withStatus('Passed')
            .withScore(90)
            .put('PW_Completed_On__c', Date.today().addMonths(-1))
            .put('PW_Expires_On__c', Date.today().addYears(1))
            .insertOne();
        volunteer(course('Forklift Basics', 60, 12), 'Enrolled', 0);
        RestResponse response;
        System.runAs(visitor()) {
            Test.startTest();
            response = call('listMyCourses', new Map<String, Object>{ 'session' => ana.session });
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'Ana gets her courses');
        Map<String, Map<String, Object>> byName = new Map<String, Map<String, Object>>();
        for (Object item : (List<Object>) answer(response)) {
            Map<String, Object> mine = (Map<String, Object>) item;
            byName.put((String) mine.get('name'), mine);
        }
        Assert.areEqual(new Set<String>{ 'Safe Lifting', 'Food Handling' }, byName.keySet(), 'Only Ana\'s courses');
        Assert.areEqual('Enrolled', byName.get('Safe Lifting').get('status'), 'Safe Lifting is Enrolled');
        Map<String, Object> passed = byName.get('Food Handling');
        Assert.areEqual('Passed', passed.get('status'), 'Food Handling is Passed');
        Assert.areEqual(90, passed.get('score'), 'Food Handling score');
        Assert.isNotNull(passed.get('completedOn'), 'Food Handling completedOn');
        Assert.isNotNull(passed.get('expiresOn'), 'Food Handling expiresOn');
    }

    // --- getQuiz ------------------------------------------------------------------------------------

    @IsTest
    static void theQuizWithoutAnswers() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        RestResponse response;
        System.runAs(visitor()) {
            response = call(
                'getQuiz',
                new Map<String, Object>{ 'session' => ana.session, 'enrollmentId' => ana.enrollment.Id }
            );
        }
        Assert.areEqual(200, response.statusCode, 'Ana gets her quiz');
        List<Object> quiz = (List<Object>) answer(response);
        Assert.areEqual(3, quiz.size(), 'Three questions');
        for (Integer index = 0; index < 3; index++) {
            Map<String, Object> question = (Map<String, Object>) quiz[index];
            Assert.areEqual(ana.questions[index].Id, question.get('questionId'), 'Questions come in order');
            Assert.areEqual(new List<Object>{ 'Right', 'Wrong' }, question.get('options'), 'Options, one per line');
            Assert.areEqual(
                new Set<String>{ 'questionId', 'prompt', 'options' },
                question.keySet(),
                'No right choice, correctIndex, or passing score is sent'
            );
        }
        String body = response.responseBody.toString();
        Assert.isFalse(body.containsIgnoreCase('correct'), 'No correctIndex anywhere in the answer');
        Assert.isFalse(body.containsIgnoreCase('PW_Right_Choice'), 'No right choice anywhere in the answer');
        Assert.isFalse(body.containsIgnoreCase('passingScore'), 'No passing score anywhere in the answer');
    }

    @IsTest
    static void getQuizIsRefusedWhenItIsNotOpen() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Map<String, Volunteer> byStatus = new Map<String, Volunteer>{
            'Expired' => volunteer(lifting, 'Expired', 1),
            'Passed' => volunteer(lifting, 'Passed', 1)
        };
        Map<String, RestResponse> responses = new Map<String, RestResponse>();
        System.runAs(visitor()) {
            for (String status : byStatus.keySet()) {
                Volunteer ana = byStatus.get(status);
                responses.put(
                    status,
                    call(
                        'getQuiz',
                        new Map<String, Object>{ 'session' => ana.session, 'enrollmentId' => ana.enrollment.Id }
                    )
                );
            }
        }
        for (String status : responses.keySet()) {
            RestResponse response = responses.get(status);
            Assert.areEqual(400, response.statusCode, status + ': refused with 400');
            Assert.areEqual(QUIZ_CLOSED, PW_RestTestSupport.labelOf(response), status + ': the quiz is closed');
        }
    }

    @IsTest
    static void aVolunteerCannotOpenSomeoneElsesQuiz() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        Volunteer ben = volunteer(lifting, 'Enrolled', 0);
        RestResponse response;
        RestResponse still;
        System.runAs(visitor()) {
            response = call(
                'getQuiz',
                new Map<String, Object>{ 'session' => ana.session, 'enrollmentId' => ben.enrollment.Id }
            );
            still = call('listMyCourses', new Map<String, Object>{ 'session' => ana.session });
        }
        Assert.areEqual(NOT_FOUND, PW_RestTestSupport.labelOf(response), 'Ben\'s enrollment is not found for Ana');
        Assert.isFalse(response.responseBody.toString().contains('prompt'), 'No question is in the answer');
        Assert.areEqual(200, still.statusCode, 'Ana stays signed in');
    }

    // --- submitQuiz ---------------------------------------------------------------------------------

    @IsTest
    static void aPassCreatesACredentialWithItsExpiry() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        RestResponse response;
        System.runAs(visitor()) {
            Test.startTest();
            response = call('submitQuiz', submission(ana, 2, 3));
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'The quiz is scored');
        Map<String, Object> result = (Map<String, Object>) answer(response);
        Date expires = Date.today().addMonths(12);
        Assert.areEqual(true, result.get('passed'), 'passed');
        Assert.areEqual(67, result.get('score'), '2 of 3 right is 67');
        Assert.isNotNull(result.get('credentialId'), 'credentialId');
        Assert.areEqual(String.valueOf(expires), result.get('expiresOn'), 'expiresOn is 12 months on');
        PW_Course_Enrollment__c saved = reread(ana.enrollment.Id);
        Assert.areEqual('Passed', saved.PW_Status__c, 'Status Passed');
        Assert.areEqual(67, saved.PW_Score__c, 'Score 67');
        Assert.areEqual(1, saved.PW_Attempts__c, 'Attempts 1');
        Assert.areEqual(Date.today(), saved.PW_Completed_On__c, 'Completed today');
        Assert.areEqual(expires, saved.PW_Expires_On__c, 'Expires in 12 months');
        PW_Qualification__c credential = [
            SELECT
                Id,
                PW_Qualification_Type__c,
                PW_Qualification_Name__c,
                PW_Status__c,
                PW_Issued_On__c,
                PW_Expires_On__c
            FROM PW_Qualification__c
            WHERE PW_Contact__c = :ana.person.Id
        ];
        Assert.areEqual('Training', credential.PW_Qualification_Type__c, 'Credential type');
        Assert.areEqual('Safe Lifting', credential.PW_Qualification_Name__c, 'Credential name');
        Assert.areEqual('Valid', credential.PW_Status__c, 'Credential status');
        Assert.areEqual(Date.today(), credential.PW_Issued_On__c, 'Issued today');
        Assert.areEqual(expires, credential.PW_Expires_On__c, 'Credential expiry');
        Assert.areEqual(credential.Id, saved.PW_Qualification__c, 'The enrollment points to the credential');
        Assert.areEqual(String.valueOf(credential.Id), result.get('credentialId'), 'The answer names it');
    }

    @IsTest
    static void aFailMakesNoCredentialAndCanBeTriedAgain() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        RestResponse response;
        RestResponse again;
        System.runAs(visitor()) {
            response = call('submitQuiz', submission(ana, 1, 3));
            again = call(
                'getQuiz',
                new Map<String, Object>{ 'session' => ana.session, 'enrollmentId' => ana.enrollment.Id }
            );
        }
        Map<String, Object> result = (Map<String, Object>) answer(response);
        Assert.areEqual(false, result.get('passed'), 'passed false');
        Assert.areEqual(33, result.get('score'), '1 of 3 right is 33');
        Assert.isNull(result.get('credentialId'), 'No credentialId');
        PW_Course_Enrollment__c saved = reread(ana.enrollment.Id);
        Assert.areEqual('Failed', saved.PW_Status__c, 'Status Failed');
        Assert.areEqual(1, saved.PW_Attempts__c, 'Attempts 1');
        Assert.areEqual(0, credentialsOf(ana.person.Id), 'No credential');
        Assert.areEqual(200, again.statusCode, 'Ana can still open the quiz');
    }

    @IsTest
    static void submitIsRefusedWhenAQuestionHasNoAnswer() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        RestResponse response;
        System.runAs(visitor()) {
            response = call('submitQuiz', submission(ana, 2, 2));
        }
        Assert.areEqual(400, response.statusCode, 'Refused with 400');
        Assert.areEqual(ANSWERS_MISSING, PW_RestTestSupport.labelOf(response), 'Every question needs an answer');
        Assert.areEqual(0, reread(ana.enrollment.Id).PW_Attempts__c ?? 0, 'Attempts still 0');
    }

    @IsTest
    static void submitIsRefusedWhenTheQuizIsClosed() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer expired = volunteer(lifting, 'Expired', 1);
        Volunteer outOfTries = volunteer(lifting, 'Failed', 3);
        RestResponse first;
        RestResponse second;
        System.runAs(visitor()) {
            first = call('submitQuiz', submission(expired, 3, 3));
            second = call('submitQuiz', submission(outOfTries, 3, 3));
        }
        Assert.areEqual(400, first.statusCode, 'Expired: refused with 400');
        Assert.areEqual(QUIZ_CLOSED, PW_RestTestSupport.labelOf(first), 'Expired: the quiz is closed');
        Assert.areEqual(400, second.statusCode, 'After the last try: refused with 400');
        Assert.areEqual(QUIZ_CLOSED, PW_RestTestSupport.labelOf(second), 'After the last try: the quiz is closed');
        Assert.areEqual(3, reread(outOfTries.enrollment.Id).PW_Attempts__c, 'Attempts still 3');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Qualification__c LIMIT 10], 'No new credential');
    }

    @IsTest
    static void aVolunteerCannotSubmitSomeoneElsesQuiz() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        Volunteer ben = volunteer(lifting, 'Enrolled', 0);
        Map<String, Object> body = submission(ben, 3, 3);
        body.put('session', ana.session);
        RestResponse response;
        RestResponse still;
        System.runAs(visitor()) {
            response = call('submitQuiz', body);
            still = call('listMyCourses', new Map<String, Object>{ 'session' => ana.session });
        }
        Assert.areEqual(NOT_FOUND, PW_RestTestSupport.labelOf(response), 'Ben\'s enrollment is not found for Ana');
        PW_Course_Enrollment__c bens = reread(ben.enrollment.Id);
        Assert.areEqual('Enrolled', bens.PW_Status__c, 'Ben is still Enrolled');
        Assert.areEqual(0, bens.PW_Attempts__c ?? 0, 'Ben still has Attempts 0');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Qualification__c LIMIT 10], 'Neither has a new credential');
        Assert.areEqual(200, still.statusCode, 'Ana stays signed in');
    }

    // --- sessions -----------------------------------------------------------------------------------

    @IsTest
    static void refusesAMissingExpiredRevokedForgedOrKioskSession() {
        PW_Course__c lifting = course('Safe Lifting', 60, 12);
        questions(lifting.Id);
        Volunteer ana = volunteer(lifting, 'Enrolled', 0);
        String expired = signInWith(
            ana.person.Id,
            PW_Portal_Session__c.PW_Expires_At__c,
            Datetime.now().addMinutes(-1)
        );
        String revoked = signInWith(ana.person.Id, PW_Portal_Session__c.PW_Revoked__c, true);
        String kiosk = signIn(ana.person.Id, PW_Identity.MODE_KIOSK);
        User guest = visitor();
        List<String> sessions = new List<String>{ null, '', expired, revoked, PW_Digest.randomUrlValue(), kiosk };
        List<RestResponse> responses = new List<RestResponse>();
        Integer queries;
        System.runAs(guest) {
            Test.startTest();
            for (String session : sessions) {
                Map<String, Object> submit = submission(ana, 3, 3);
                submit.put('session', session);
                responses.add(call('listMyCourses', new Map<String, Object>{ 'session' => session }));
                responses.add(
                    call(
                        'getQuiz',
                        new Map<String, Object>{ 'session' => session, 'enrollmentId' => ana.enrollment.Id }
                    )
                );
                responses.add(call('submitQuiz', submit));
            }
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(18, responses.size(), 'Three calls for each of six sessions');
        for (RestResponse response : responses) {
            Assert.areEqual(401, response.statusCode, 'Refused with 401');
            Assert.areEqual(NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), 'Not authorized');
        }
        Assert.isTrue(queries <= 18, 'At most the session lookup runs for each call, used ' + queries);
        PW_Course_Enrollment__c saved = reread(ana.enrollment.Id);
        Assert.areEqual('Enrolled', saved.PW_Status__c, 'Ana is still Enrolled');
        Assert.areEqual(0, saved.PW_Attempts__c ?? 0, 'Ana still has Attempts 0');
    }
}
