// Regression script for INC-005 (UI, through the screens): Tell us how it went.
// Skeleton written by tools/generators/regression from the @card:INC-005 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-005 Tell us how it went', () => {
    test.fixme('A volunteer answers a survey once @card:INC-005', { tag: '@ui' }, async () => {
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

    test.fixme('A survey for a shift they missed is not shown @card:INC-005', { tag: '@ui' }, async () => {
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

    test.fixme('Comments can be anonymous @card:INC-005', { tag: '@ui' }, async () => {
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

    test.fixme('The surveys page sends a signed-out person to Sign in @card:INC-005', { tag: '@ui' }, async () => {
        // Tags: @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And nobody is signed in to the portal
        // When the visitor opens the portal at "#/surveys"
        // Then the page shows Sign in
        // And no signed-in operation was called
    });

    test.fixme('A 401 answer on the surveys page clears the session @card:INC-005', { tag: '@ui' }, async () => {
        // Tags: @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And "Ava Reed" is signed in to the portal by magic link
        // And her Portal Session is revoked
        // When "Ava Reed" opens the portal at "#/surveys"
        // Then the stored session is cleared and the page shows Sign in
        // And the session key appeared only in POST bodies, never in a URL or a log line
    });

    test.fixme('The surveys page shows refusals in plain words @card:INC-005', { tag: '@ui' }, async () => {
        // Tags: @card:INC-005 @ui @op:Incidents.submitSurvey @guest @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And "Ava Reed" is signed in to the portal by magic link
        // And these cases, each tried on its own:
        //   | labelKey                      | message                                                    |
        //   | PW_Error_Not_Authorized       | You can't do that. Sign in again, or ask a coordinator for access. |
        //   | PW_Error_Inc_Already_Answered | You already answered this survey. Thank you!               |
        //   | PW_Error_Inc_Bad_Rating       | Pick a rating from 1 to 5.                                 |
        // And Incidents.submitSurvey is set to fail with the case's labelKey
        // When "Ava Reed" submits a survey on "#/surveys"
        // Then the step shows the case's message
    });

    test.fixme('The surveys page works on a small screen and by keyboard @card:INC-005', { tag: '@ui' }, async () => {
        // Tags: @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens "#/surveys" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
        // Then every control is reachable with visible focus and nothing is cut off
        // And axe finds no WCAG 2.1 AA violations
    });

    test.fixme('The surveys list stays usable with 200 surveys waiting @card:INC-005', { tag: '@ui' }, async () => {
        // Tags: @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @bulk @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And listMySurveys returns 200 SurveyPrompts
        // When "Ava Reed" opens the portal at "#/surveys"
        // Then the list is paged and every row is reachable by keyboard
    });
});
