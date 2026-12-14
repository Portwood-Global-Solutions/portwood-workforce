// Regression script for TRN-008 (API, through the Apex REST resources): Manage who takes a course.
// Skeleton written by tools/generators/regression from the @card:TRN-008 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-008 Manage who takes a course', () => {
    test.fixme('A coordinator enrolls volunteers found by name @card:TRN-008', { tag: '@api' }, async () => {
        // Tags: @card:TRN-008 @api @ui @op:People.listPeople @op:Training.enrollInCourse @op:Training.listCourseRoster
        // Given a coordinator has the Console open on the course "Safe Lifting"
        // And volunteers "Ana Ruiz" and "Ben Cole", not enrolled
        // When the coordinator clicks Enroll people, types "Ruiz", picks Ana, types "Cole", picks Ben, and presses the blue Enroll button
        // Then Ana and Ben each have an Enrollment in "Safe Lifting" with Status "Enrolled"
        // And the roster lists them by name, from Training.listCourseRoster
    });

    test.fixme('A coordinator records in-person results for a class @card:TRN-008', { tag: '@api' }, async () => {
        // Tags: @card:TRN-008 @api @ui @op:Training.listCourseRoster @op:Training.recordCourseResults
        // Given a coordinator has the Console open on Training
        // And an in-person course "First Aid Basics" with Valid For (Months) 24
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" Enrolled in it
        // When the coordinator opens "First Aid Basics", clicks Record results, marks Ana and Ben Passed and Cara Failed with today's date, and saves
        // Then the course shows 3 enrolled and 2 passed
        // And Ana and Ben each have a Valid Credential for "First Aid Basics" expiring in 24 months
        // And Cara's enrollment is "Failed" and she has no Credential
    });

    test.fixme('Enrolling into a removed course says what happened @card:TRN-008', { tag: '@api' }, async () => {
        // Tags: @card:TRN-008 @api @ui @op:Training.enrollInCourse @negative
        // Given a coordinator has the Console open on Training
        // And a course "Old Course" that another coordinator deletes while the Enroll people box is open
        // When the coordinator picks Ana in the Enroll people box and confirms
        // Then the step shows the message for "PW_Error_Not_Found"
        // And no Course Enrollment is created
    });

    test.fixme(
        'A coordinator gives a volunteer more quiz tries from the course @card:TRN-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:TRN-008 @api @ui @op:Training.listCourseRoster @op:Training.grantQuizTries
            // Given a coordinator has the Console open on the course "Safe Lifting"
            // And "Ana Ruiz" used all 3 quiz tries and did not pass
            // When the coordinator ticks Ana in the enrolled list and clicks Give more tries
            // Then Ana's row shows Status "Enrolled" and 0 tries used
            // And the screen says Ana can take the quiz again
        }
    );
});
