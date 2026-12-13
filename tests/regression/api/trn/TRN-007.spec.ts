// Regression script for TRN-007 (API, through the Apex REST resources): Training service: course roster.
// Skeleton written by tools/generators/regression from the @card:TRN-007 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-007 Training service: course roster', () => {
    test.fixme('The roster of a course, sorted by name @card:TRN-007', { tag: '@api' }, async () => {
        // Tags: @card:TRN-007 @api @op:Training.listCourseRoster
        // Given a course "Safe Lifting" with a quiz
        // And "Ben Cole" Passed it on the 3rd try last week with score 90, and "Ana Ruiz" is Enrolled with no tries
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator calls Training.listCourseRoster for "Safe Lifting"
        // Then the answer has 2 CourseEnrollmentViews: "Ana Ruiz" (Enrolled, 0 attempts) and then "Ben Cole" (Passed, score 90, 3 attempts, passedOn last week)
        // And the call stays within 2 SOQL queries and 0 DML statements
    });

    test.fixme('Course roster is refused for a course that does not exist @card:TRN-007', { tag: '@api' }, async () => {
        // Tags: @card:TRN-007 @api @op:Training.listCourseRoster @negative
        // Given a coordinator with the PW_Coordinator permission set group
        // When the coordinator calls Training.listCourseRoster for a course Id that was deleted
        // Then the call is refused with "PW_Error_Not_Found"
    });
});
