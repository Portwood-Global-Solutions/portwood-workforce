// Regression script for TRN-003 (API, through the Apex REST resources): Build a training course.
// Skeleton written by tools/generators/regression from the @card:TRN-003 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-003 Build a training course', () => {
    test.fixme(
        'A coordinator publishes a course with a three-question quiz @card:TRN-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse @op:Training.listCourses
            // Given a coordinator has the Console open on New Course
            //   """
            //   {{org}}/lightning/n/PW_Console#/training/new
            //   """
            // When the coordinator names the course "Safe Lifting", adds a video link, adds three quiz questions with their right answers, sets the passing score to 80, presses the blue button on each step, and presses Publish on the review step
            // Then the review step read back "Safe Lifting, video, 3 questions, pass at 80%" before Publish
            // And the Training list shows "Safe Lifting" with 3 questions and 0 enrolled
            // And a Course "Safe Lifting" exists with Passing Score 80, Active true, and 3 Quiz Questions
            // And the screen offers Enroll people as the next step
        }
    );

    test.fixme('A course needs a passing score before it is published @card:TRN-003', { tag: '@api' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse @negative
        // Given a coordinator has the Console open on New Course
        // When the coordinator names the course "Safe Lifting", adds three quiz questions, leaves the passing score empty, and presses the blue button on the Quiz step
        // Then the Quiz step shows, in plain words, that the passing score is needed
        // And the wizard stays on the Quiz step
        // And no Course is saved
    });

    test.fixme('A quiz course with no questions says what to fix @card:TRN-003', { tag: '@api' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse @negative
        // Given a coordinator has the Console open on New Course
        // When the coordinator names the course "Food Safety Quiz", picks Quiz as the delivery, adds no questions, sets the passing score to 80, and presses Publish
        // Then the step shows the message for "PW_Error_Trn_No_Questions"
        // And no Course is saved
    });

    test.fixme('A coordinator records in-person results for a class @card:TRN-003', { tag: '@api' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.recordCourseResults @op:Training.enrollInCourse
        // Given a coordinator has the Console open on Training
        // And an in-person course "First Aid Basics" with Valid For (Months) 24
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" Enrolled in it
        // When the coordinator opens "First Aid Basics", clicks Record results, marks Ana and Ben Passed and Cara Failed with today's date, and saves
        // Then the course shows 3 enrolled and 2 passed
        // And Ana and Ben each have a Valid Credential for "First Aid Basics" expiring in 24 months
        // And Cara's enrollment is "Failed" and she has no Credential
    });

    test.fixme('Enrolling into a removed course says what happened @card:TRN-003', { tag: '@api' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.enrollInCourse @negative
        // Given a coordinator has the Console open on Training
        // And a course "Old Course" that another coordinator deletes while the Enroll people box is open
        // When the coordinator picks Ana in the Enroll people box and confirms
        // Then the step shows the message for "PW_Error_Not_Found"
        // And no Course Enrollment is created
    });

    test.fixme(
        'Stop keeps the course as a draft and the wizard opens where it stopped @card:TRN-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse
            // Given a coordinator has the Console open on New Course
            // When the coordinator names the course "Safe Lifting", goes on to the Quiz step, and presses Stop
            // Then Home lists an unfinished wizard for "Safe Lifting"
            // And opening it again shows the Quiz step with the name already filled in
            // And no Course is active yet
        }
    );
});
