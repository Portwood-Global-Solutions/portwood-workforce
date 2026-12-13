// Regression script for TRN-001 (API, through the Apex REST resources): Training service: courses.
// Skeleton written by tools/generators/regression from the @card:TRN-001 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-001 Training service: courses', () => {
    test.fixme('Save a course and its quiz questions @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.saveCourse
        // Given a coordinator
        // When the coordinator saves a course:
        //   """
        //   { "draft": {
        //       "name": "Safe Lifting", "delivery": "Video", "contentUrl": "https://example.org/safe-lifting",
        //       "passingScore": 80, "validForMonths": 12,
        //       "questions": [
        //         { "prompt": "Bend at the...", "options": ["Knees", "Waist"], "correctIndex": 0 },
        //         { "prompt": "Heavy boxes need...", "options": ["One person", "Two people"], "correctIndex": 1 },
        //         { "prompt": "Before you lift, you...", "options": ["Check the path", "Run"], "correctIndex": 0 }
        //       ] } }
        //   """
        // Then a Course "Safe Lifting" exists with Delivery "Video", Passing Score 80, Valid For (Months) 12, and Active true
        //   """
        //   Course = PW_Course__c (PW_Delivery__c, PW_Content_Link__c, PW_Minimum_Score__c = 80, PW_Valid_For_Months__c = 12, PW_Active__c)
        //   """
        // And the course has 3 Quiz Questions in the order given, each with its Choices and Right Choice
        //   """
        //   Quiz Question = PW_Quiz_Question__c (PW_Course__c, PW_Prompt__c, PW_Choices__c, PW_Right_Choice__c, PW_Order__c)
        //   """
        // And the answer is a CourseView with questionCount 3, enrolled 0, and passed 0
    });

    test.fixme('Saving a course again replaces its questions @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.saveCourse
        // Given a coordinator
        // And a course "Safe Lifting" with 3 quiz questions
        // When the coordinator saves "Safe Lifting" again by its courseId with 2 questions
        // Then the course has exactly 2 Quiz Questions
        // And the answer is a CourseView with questionCount 2
    });

    test.fixme(
        'Save course is refused: A quiz needs at least one question @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.saveCourse @negative
            // Given a coordinator
            // When the coordinator saves a course "Food Safety Quiz" with Delivery "Quiz Only", Passing Score 80, and no questions
            // Then the call is refused with "PW_Error_Trn_No_Questions"
            // And no Course is saved
        }
    );

    test.fixme(
        'Save course is refused when quiz questions have no passing score @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.saveCourse @negative
            // Given a coordinator
            // When the coordinator saves a course "Safe Lifting" with Delivery "Video", 3 quiz questions, and no Passing Score
            // Then the call is refused with "PW_Error_Trn_No_Min_Score"
            // And no Course is saved
        }
    );

    test.fixme('The quiz closes after the last allowed try @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
        // Given Portwood Settings has Quiz Tries 3
        //   """
        //   PW_Settings__mdt.PW_Quiz_Attempts__c = 3
        //   """
        // And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Failed" and Attempts 3
        // And Ana is signed in to the portal
        // When Ana submits answers to all questions for that enrollment
        // Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
        // And her enrollment still has Attempts 3
    });

    test.fixme('A coordinator gives more quiz tries @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.grantQuizTries
        // Given a coordinator
        // And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Failed" and Attempts 3
        // When the coordinator gives Ana more tries
        //   """
        //   { "enrollmentIds": ["{Ana's Safe Lifting enrollment}"] }
        //   """
        // Then Ana's enrollment has Status "Enrolled" and Attempts 0
        // And the answer has 1 RecordResult with success true
        // And Ana can open the quiz again
    });

    test.fixme('Save course is refused when the name is blank @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.saveCourse @negative
        // Given a coordinator
        // When the coordinator saves a course with a blank name, Delivery "Reading", and one question
        // Then the call is refused with "PW_Error_Validation"
        // And no Course is saved
    });

    test.fixme(
        "Save course is refused when a question's right answer is not one of its options @card:TRN-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.saveCourse @negative
            // Given a coordinator
            // When the coordinator saves a course "Safe Lifting" with one question that has 2 options and correctIndex 5
            // Then the call is refused with "PW_Error_Validation"
            // And no Course is saved
        }
    );

    test.fixme(
        'Save course changes nothing for a user without a Portwood permission set @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.saveCourse @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Safety_Officer, PW_Chapter_Coordinator
            //   """
            // When that user saves a course "Safe Lifting" with one question
            // Then the call is refused
            // And no Course is saved
        }
    );

    test.fixme('Courses with enrollment counts @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.listCourses
        // Given a coordinator
        // And a course "Safe Lifting" with 3 questions, 5 Course Enrollments, and 2 of them Passed
        // And a course "Food Handling" with Delivery "In Person", no questions, and no enrollments
        // When the coordinator lists the courses
        // Then the answer has 2 CourseViews
        // And "Safe Lifting" has questionCount 3, enrolled 5, and passed 2
        // And "Food Handling" has delivery "In Person", questionCount 0, enrolled 0, and passed 0
    });

    test.fixme('Enroll volunteers in a course and email them the link @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.enrollInCourse
        // Given a coordinator
        // And a course "Safe Lifting"
        // And volunteers "Ana Ruiz" and "Ben Cole"
        // When the coordinator enrolls Ana and Ben in "Safe Lifting"
        // Then Ana and Ben each have a Course Enrollment in "Safe Lifting" with Status "Enrolled" and Attempts 0
        //   """
        //   Course Enrollment = PW_Course_Enrollment__c (PW_Contact__c, PW_Course__c, PW_Status__c = Enrolled, PW_Attempts__c = 0)
        //   """
        // And a "Course enrollment" email (PW_Course_Enrollment) with a link to the course is queued for Ana and for Ben
        // And the answer has 2 RecordResults with success true
    });

    test.fixme(
        'Enrolling someone already enrolled does not make a second enrollment @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.enrollInCourse
            // Given a coordinator
            // And a volunteer "Ana Ruiz" already Enrolled in "Safe Lifting"
            // When the coordinator enrolls Ana in "Safe Lifting" again
            // Then Ana still has exactly one Course Enrollment in "Safe Lifting"
            // And no second "Course enrollment" email is queued for Ana
        }
    );

    test.fixme('Enroll is refused for a course that no longer exists @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.enrollInCourse @negative
        // Given a coordinator
        // And a course "Old Course" that was deleted
        // And a volunteer "Ana Ruiz"
        // When the coordinator enrolls Ana in "Old Course"
        // Then the call is refused with "PW_Error_Not_Found"
        // And no Course Enrollment is created
        // And no email is queued
    });

    test.fixme('Enroll is refused for more than 200 people @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.enrollInCourse @negative
        // Given a coordinator
        // And a course "Safe Lifting"
        // And 201 volunteers
        // When the coordinator enrolls all 201 in "Safe Lifting" in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Course Enrollment is created
    });

    test.fixme('Enroll 200 volunteers in one call @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.enrollInCourse @bulk
        // Given a coordinator
        // And a course "Safe Lifting"
        // And 200 volunteers
        // When the coordinator enrolls all 200 in "Safe Lifting"
        // Then each of the 200 volunteers has a Course Enrollment with Status "Enrolled"
        // And 200 "Course enrollment" emails (PW_Course_Enrollment) are queued
        // And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme('Record in-person results; a pass creates the credential @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.recordCourseResults
        // Given a coordinator
        // And an in-person course "First Aid Basics" with Passing Score 70 and Valid For (Months) 24
        // And volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "First Aid Basics"
        // When the coordinator records the class results:
        //   """
        //   { "results": [
        //       { "enrollmentId": "{Ana's enrollment}", "status": "Passed", "score": 90, "completedOn": "<today>" },
        //       { "enrollmentId": "{Ben's enrollment}", "status": "Failed", "score": 50, "completedOn": "<today>" } ] }
        //   """
        // Then Ana's enrollment has Status "Passed", Score 90, Completed On today, and Expires On today + 24 months
        // And Ana has a Credential with Type "Training", Credential Name "First Aid Basics", Status "Valid", Issued On today, Expires On today + 24 months, and Course "First Aid Basics"
        //   """
        //   Credential = PW_Qualification__c (PW_Qualification_Type__c = Training, PW_Qualification_Name__c, PW_Status__c = Valid, PW_Issued_On__c, PW_Expires_On__c, PW_Course__c)
        //   PW_Course_Enrollment__c.PW_Qualification__c points to it
        //   """
        // And Ana's enrollment points to her new Credential
        // And Ben's enrollment has Status "Failed" and Score 50, and Ben has no Credential
        // And the answer has 2 RecordResults with success true
    });

    test.fixme(
        'Record results is refused when a result has no completion date @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.recordCourseResults @negative
            // Given a coordinator
            // And a volunteer "Ana Ruiz" Enrolled in "First Aid Basics"
            // When the coordinator records Ana as Passed with score 90 and no completedOn date
            // Then the call is refused with "PW_Error_Validation"
            // And Ana's enrollment is still "Enrolled" and she has no Credential
        }
    );

    test.fixme('Record results is refused for more than 200 results @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.recordCourseResults @negative
        // Given a coordinator
        // And 201 enrollments in "First Aid Basics"
        // When the coordinator records 201 results in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And every enrollment is still "Enrolled"
    });

    test.fixme('Record 200 in-person passes in one call @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.recordCourseResults @bulk
        // Given a coordinator
        // And an in-person course "First Aid Basics" with Valid For (Months) 24
        // And 200 volunteers Enrolled in "First Aid Basics"
        // When the coordinator records all 200 as Passed with score 85 today
        // Then all 200 enrollments are "Passed" and each volunteer has one Valid Credential for "First Aid Basics"
        // And the answer has 200 RecordResults with success true
        // And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme("The signed-in volunteer's courses @card:TRN-001", { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.listMyCourses @guest
        // Given a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" and Passed in "Food Handling" last month, with Expires On next year
        // And a volunteer "Ben Cole" Enrolled in "Forklift Basics"
        // And Ana is signed in to the portal
        // When Ana lists her courses
        //   """
        //   POST /services/apexrest/portwood/v1/training/listMyCourses  { "session": "<Ana's session key>" }
        //   """
        // Then the answer has 2 MyCourses: "Safe Lifting" with status "Enrolled", and "Food Handling" with status "Passed", its score, completedOn, and expiresOn
        // And "Forklift Basics" is not in the answer
    });

    test.fixme(
        "The quiz for one of the signed-in volunteer's enrollments, without answers @card:TRN-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.getQuiz @guest
            // Given a course "Safe Lifting" with 3 quiz questions
            // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
            // And Ana is signed in to the portal
            // When Ana asks for the quiz for her "Safe Lifting" enrollment
            // Then the answer has 3 PortalQuizQuestions in order, each with a questionId, prompt, and options
            // And no part of the answer carries the right choice, a correctIndex, or the passing score
        }
    );

    test.fixme(
        'Get quiz is refused: This quiz is not open for you right now @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.getQuiz @guest @negative
            // Given a course "Safe Lifting" with 3 quiz questions
            // And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
            // And Ana is signed in to the portal
            // When Ana asks for the quiz for that enrollment
            // Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
            // And no question is in the answer
        }
    );

    test.fixme('Get quiz is refused once the course is already passed @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.getQuiz @guest @negative
        // Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Passed"
        // And Ana is signed in to the portal
        // When Ana asks for the quiz for that enrollment
        // Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
    });

    test.fixme("A volunteer cannot open someone else's quiz @card:TRN-001", { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.getQuiz @guest @negative @security
        // Given volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "Safe Lifting"
        // And Ana is signed in to the portal
        // When Ana asks for the quiz with Ben's enrollment Id
        // Then the call is refused with "PW_Error_Not_Authorized"
        // And no question is in the answer
    });

    test.fixme(
        "Score the signed-in volunteer's quiz; a pass creates a credential with its expiry @card:TRN-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest
            // Given a course "Safe Lifting" with 3 quiz questions, Passing Score 60, and Valid For (Months) 12
            // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" with Attempts 0
            // And Ana is signed in to the portal
            // When Ana submits answers to all 3 questions, 2 of them right
            // Then the answer is a QuizResult with passed true, score 67, a credentialId, and expiresOn today + 12 months
            // And Ana's enrollment has Status "Passed", Score 67, Attempts 1, Completed On today, and Expires On today + 12 months
            // And Ana has a Credential with Type "Training", Credential Name "Safe Lifting", Status "Valid", Issued On today, and Expires On today + 12 months
            // And her enrollment points to that Credential
        }
    );

    test.fixme('A failed quiz makes no credential and can be tried again @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest
        // Given a course "Safe Lifting" with 3 quiz questions and Passing Score 60
        // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" with Attempts 0
        // And Ana is signed in to the portal
        // When Ana submits answers to all 3 questions, 1 of them right
        // Then the answer is a QuizResult with passed false, score 33, and no credentialId
        // And Ana's enrollment has Status "Failed" and Attempts 1
        // And Ana has no Credential for "Safe Lifting"
        // And Ana can still open the quiz for that enrollment
    });

    test.fixme('Submit quiz is refused when a question has no answer @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
        // Given a course "Safe Lifting" with 3 quiz questions
        // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
        // And Ana is signed in to the portal
        // When Ana submits answers to only 2 of the 3 questions
        // Then the call is refused with "PW_Error_Trn_Answers_Missing" with status 400
        // And Ana's enrollment is unchanged, with Attempts 0
    });

    test.fixme('Submit quiz is refused when the quiz is closed @card:TRN-001', { tag: '@api' }, async () => {
        // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
        // Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
        // And Ana is signed in to the portal
        // When Ana submits answers to all questions for that enrollment
        // Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
        // And Ana has no new Credential
    });

    test.fixme(
        "A volunteer cannot submit a quiz for someone else's enrollment @card:TRN-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.submitQuiz @guest @negative @security
            // Given volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "Safe Lifting"
            // And Ana is signed in to the portal
            // When Ana submits all right answers with Ben's enrollment Id
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And Ben's enrollment is still "Enrolled" with Attempts 0
            // And neither Ana nor Ben has a new Credential
        }
    );

    test.fixme(
        'Training courses refuses a missing, expired, or forged session @card:TRN-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-001 @api @op:Training.listMyCourses @op:Training.getQuiz @op:Training.submitQuiz @guest @negative @security
            // Given a volunteer "Ana Ruiz" Enrolled in "Safe Lifting", which has 3 quiz questions
            // When each of these sessions calls listMyCourses, getQuiz for Ana's enrollment, and submitQuiz with all right answers for Ana's enrollment:
            //   | session                                                    |
            //   | no session                                                 |
            //   | a blank session                                            |
            //   | an expired session for Ana                                 |
            //   | a revoked session for Ana                                  |
            //   | a forged session                                           |
            //   | a session for Ana without the self scope (a kiosk session) |
            // Then every call is refused with "PW_Error_Not_Authorized" with status 401
            // And no query runs after the session check
            // And Ana's enrollment is still "Enrolled" with Attempts 0
        }
    );
});
