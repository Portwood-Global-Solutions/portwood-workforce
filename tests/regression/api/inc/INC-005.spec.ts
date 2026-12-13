// Regression script for INC-005 (API, through the Apex REST resources): Tell us how it went.
// Skeleton written by tools/generators/regression from the @card:INC-005 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-005 Tell us how it went', () => {
    test.fixme('A volunteer answers a survey once @card:INC-005', { tag: '@api' }, async () => {
        // Tags: @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/surveys", picks 5 stars for "Friday Pack", clicks the blue button, and then reloads the page
        // Then the page thanked "Ava Reed" and "Friday Pack" is no longer in the list
        // And exactly one Survey Response is saved for "Ava Reed" with Rating 5
    });

    test.fixme('A survey for a shift they missed is not shown @card:INC-005', { tag: '@api' }, async () => {
        // Tags: @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "No Show"
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/surveys"
        // Then "Friday Pack" is not in the list
    });

    test.fixme('Comments can be anonymous @card:INC-005', { tag: '@api' }, async () => {
        // Tags: @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" rates "Friday Pack" 4, writes the comment "More gloves please", checks "Keep my comment anonymous", and clicks the blue button
        // Then one Survey Response is saved with Rating 4, Comments "More gloves please", and Keep Name Hidden checked
        // And the comment shows without "Ava Reed"'s name on the satisfaction screen
    });
});
