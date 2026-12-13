// Regression script for INC-004 (UI, through the screens): See how volunteers feel.
// Skeleton written by tools/generators/regression from the @card:INC-004 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-004 See how volunteers feel', () => {
    test.fixme('A coordinator sees the score for one program @card:INC-004', { tag: '@ui' }, async () => {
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

    test.fixme('Comments show without names when people asked @card:INC-004', { tag: '@ui' }, async () => {
        // Tags: @card:INC-004 @ui @op:Incidents.getSatisfaction
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And 12 Survey Responses for Program "Food Bank" submitted this month
        // And one of them, from "Ava Reed", has Comments "Loved it" and asked to stay anonymous
        // When "Casey Coordinator" opens the Console at "#/surveys" for Program "Food Bank"
        // Then the comment "Loved it" is shown
        // And the name "Ava Reed" is not shown next to it
    });

    test.fixme('A program with few answers says so @card:INC-004', { tag: '@ui' }, async () => {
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

    test.fixme('The satisfaction screen shows a plain-words error @card:INC-004', { tag: '@ui' }, async () => {
        // Tags: @card:INC-004 @ui @op:Incidents.getSatisfaction @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And Incidents.getSatisfaction is set to fail with "PW_Error_Validation"
        // When "Casey Coordinator" opens the Console at "#/surveys"
        // Then the screen shows "Something needs a fix. Check the answers marked in red."
    });

    test.fixme('The satisfaction list stays usable with 200 rows @card:INC-004', { tag: '@ui' }, async () => {
        // Tags: @card:INC-004 @ui @op:Incidents.getSatisfaction @bulk @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And getSatisfaction returns 200 rows
        // When "Casey Coordinator" opens the Console at "#/surveys"
        // Then the list is paged, sortable, and every row is reachable by keyboard
        // And axe finds no WCAG 2.1 AA violations
    });
});
