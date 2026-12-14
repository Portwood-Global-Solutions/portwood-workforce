// Regression script for MAT-008 (API, through the Apex REST resources): Matching service: score many shifts in one call.
// Skeleton written by tools/generators/regression from the @card:MAT-008 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-008 Matching service: score many shifts in one call', () => {
    test.fixme(
        'Score 50 shifts for 400 volunteers with a fixed number of queries @card:MAT-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-008 @api @op:Matching.scoreForShifts @system @bulk
            // Given 50 open Shifts in the next week across 5 Roles with Skills
            // And 400 Active volunteers with Skills, weekly Availability, and past Assignments
            // When the system calls Matching.scoreForShifts with the 50 shiftIds and the 400 contactIds
            // Then the answer has one ShiftScores per shift, in the order given, each with 400 candidates best first
            // And the call uses at most 5 SOQL queries, 0 DML statements, and 15000 ms of CPU
            // And a call with 1 shift uses the same number of queries
        }
    );

    test.fixme('Scores for many shifts match scoring each shift alone @card:MAT-008', { tag: '@api' }, async () => {
        // Tags: @card:MAT-008 @api @op:Matching.scoreForShifts @op:Matching.scoreForShift @system
        // Given a Shift "Monday Sort" needing the Important Skill "Forklift"
        // And "Ava Reed" has "Forklift", a weekly window covering the shift, lives 4 km away, and last served 20 days ago
        // And "Ben Ortiz" has no history, no matching Skill, and lives 50 km away
        // When the system scores both for "Monday Sort" with scoreForShifts and with scoreForShift
        // Then both answers are the same
        // And "Ava Reed" has skillScore 40, availabilityScore 20, distanceScore 15, and recencyScore 10
        // And "Ben Ortiz" has skillScore 0, distanceScore 0, and reliabilityScore 8
    });
});
