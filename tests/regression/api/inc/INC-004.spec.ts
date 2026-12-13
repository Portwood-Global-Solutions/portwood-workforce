// Regression script for INC-004 (API, through the Apex REST resources): See how volunteers feel.
// Skeleton written by tools/generators/regression from the @card:INC-004 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-004 See how volunteers feel', () => {
    test.fixme('A coordinator sees the score for one program @card:INC-004', { tag: '@api' }, async () => {
        // Tags: @card:INC-004 @api @ui @op:Incidents.getSatisfaction
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And 12 Survey Responses for Program "Food Bank" with Ratings averaging 4.5 submitted this month
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/surveys" and picks Program "Food Bank" and this month
        // Then the screen shows "Food Bank" with an average of 4.5 from 12 answers
    });

    test.fixme('A program with few answers says so @card:INC-004', { tag: '@api' }, async () => {
        // Tags: @card:INC-004 @api @ui @op:Incidents.getSatisfaction
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Tutoring" with 3 Survey Responses this month
        // When "Casey Coordinator" opens the Console at "#/surveys" for Program "Tutoring"
        // Then the screen says there are too few answers to show a score
        // And no average is shown for "Tutoring"
    });
});
