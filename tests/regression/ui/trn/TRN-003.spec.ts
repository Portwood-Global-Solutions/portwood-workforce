// Regression script for TRN-003 (UI, through the screens): Build a training course.
// Skeleton written by tools/generators/regression from the @card:TRN-003 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-003 Build a training course', () => {
    test.fixme(
        'A coordinator publishes a course with a three-question quiz @card:TRN-003',
        { tag: '@ui' },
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

    test.fixme('A course needs a passing score before it is published @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse @negative
        // Given a coordinator has the Console open on New Course
        // When the coordinator names the course "Safe Lifting", adds three quiz questions, leaves the passing score empty, and presses the blue button on the Quiz step
        // Then the Quiz step shows the message for "PW_Error_Trn_No_Min_Score"
        // And the wizard stays on the Quiz step
        // And no Course is saved
    });

    test.fixme('A quiz course with no questions says what to fix @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.saveCourse @negative
        // Given a coordinator has the Console open on New Course
        // When the coordinator names the course "Food Safety Quiz", picks Quiz Only as the delivery, adds no questions, sets the passing score to 80, and presses Publish
        // Then the step shows the message for "PW_Error_Trn_No_Questions"
        // And no Course is saved
    });

    test.fixme('A coordinator records in-person results for a class @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.recordCourseResults @op:Training.enrollInCourse
        // Given a coordinator has the Console open on Training
        // And an in-person course "First Aid Basics" with Valid For (Months) 24
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" Enrolled in it
        // When the coordinator opens "First Aid Basics", clicks Record results, marks Ana and Ben Passed and Cara Failed with today's date, and saves
        // Then the course shows 3 enrolled and 2 passed
        // And Ana and Ben each have a Valid Credential for "First Aid Basics" expiring in 24 months
        // And Cara's enrollment is "Failed" and she has no Credential
    });

    test.fixme('Enrolling into a removed course says what happened @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @api @ui @op:Training.enrollInCourse @negative
        // Given a coordinator has the Console open on Training
        // And a course "Old Course" that another coordinator deletes while the Enroll people box is open
        // When the coordinator picks Ana in the Enroll people box and confirms
        // Then the step shows the message for "PW_Error_Not_Found"
        // And no Course Enrollment is created
    });

    test.fixme(
        'Stop keeps the course as a draft and the wizard opens where it stopped @card:TRN-003',
        { tag: '@ui' },
        async () => {
            // Tags: @card:TRN-003 @api @ui @op:Setup.saveWizardDraft
            // Given a coordinator has the Console open on New Course
            // When the coordinator names the course "Safe Lifting", goes on to the Quiz step, and presses Stop
            // Then a Wizard Draft for the course wizard is saved at the Quiz step through Setup.saveWizardDraft
            // And Home lists an unfinished wizard for "Safe Lifting"
            // And opening it again shows the Quiz step with the name already filled in
            // And no Course is saved yet, because Save on the review step is what publishes it
        }
    );

    test.fixme(
        'A coordinator gives a volunteer more quiz tries from the course @card:TRN-003',
        { tag: '@ui' },
        async () => {
            // Tags: @card:TRN-003 @api @ui @op:Training.grantQuizTries
            // Given a coordinator has the Console open on the course "Safe Lifting"
            // And "Ana Ruiz" used all 3 quiz tries and did not pass
            // When the coordinator ticks Ana in the enrolled list and clicks Give more tries
            // Then Ana's row shows Status "Enrolled" and 0 tries used
            // And the screen says Ana can take the quiz again
        }
    );

    test.fixme('A list of 200 courses stays usable @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @ui @op:Training.listCourses @bulk
        // Given a coordinator has the Console open on Training
        // And the org has 200 courses
        // When the coordinator opens the course list
        // Then the list shows the courses a page at a time, sorted by name
        // And the coordinator can reach every page and every row with the keyboard alone
    });

    test.fixme('The New Course wizard works with the keyboard alone @card:TRN-003', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-003 @ui @a11y
        // Given a coordinator has the Console open on New Course
        // When the coordinator builds and publishes a course using only the keyboard, giving only the required answers and pressing only the blue button
        // Then the wizard reaches Publish
        // And every control is reachable with Tab and shows a visible focus ring, and Back is a plain link
        // And axe finds no WCAG 2.1 AA violations on any step
    });
});
