// Regression script for INC-006 (UI, through the screens): Follow up an incident from its record.
// Skeleton written by tools/generators/regression from the @card:INC-006 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-006 Follow up an incident from its record', () => {
    test.fixme('A follow-up note is added @card:INC-006', { tag: '@ui' }, async () => {
        // Tags: @card:INC-006 @api @ui @op:Incidents.updateIncident
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And an Incident "INC-A" with Status "Open"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Incident "INC-A" from the Incidents list view, types "Spoke with the site lead." in the follow-up card, and clicks Save
        // Then the card shows the note "Spoke with the site lead." with today's date
        // And Incident "INC-A" has Status "Open"
    });

    test.fixme('Closing needs an outcome @card:INC-006', { tag: '@ui' }, async () => {
        // Tags: @card:INC-006 @api @ui @op:Incidents.updateIncident @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And an Incident "INC-A" with Status "Investigating"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Incident "INC-A", picks Status "Closed", leaves Outcome blank, and clicks Save
        // Then the card shows "Pick what came of it before you close this incident." next to Outcome
        // And Incident "INC-A" still has Status "Investigating"
    });

    test.fixme('Private details show only to the safety officer @card:INC-006', { tag: '@ui' }, async () => {
        // Tags: @card:INC-006 @ui @op:Incidents.updateIncident @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And an Incident "INC-A" with What Happened "Cut on left hand" reported by "Casey Coordinator"
        // When "Casey Coordinator" and then "Sam Safety" open Incident "INC-A" from the Incidents list view
        // Then the follow-up card shows "Cut on left hand" to "Sam Safety" only
        // And the follow-up card for "Casey Coordinator" shows the Type, Severity, and Status without "Cut on left hand"
    });

    test.fixme('The follow-up card shows "not found" in plain words @card:INC-006', { tag: '@ui' }, async () => {
        // Tags: @card:INC-006 @ui @op:Incidents.updateIncident @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And Incidents.updateIncident is set to fail with "PW_Error_Not_Found"
        // When "Sam Safety" saves a follow-up note on Incident "INC-A"
        // Then the card shows "We couldn't find that. It may have been removed."
    });

    test.fixme(
        'The follow-up card links to the Console and passes accessibility checks @card:INC-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INC-006 @ui @op:Incidents.updateIncident @a11y
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // When "Sam Safety" opens Incident "INC-A"
            // Then the "Open in Console" link points at "#/incidents" for Incident "INC-A"
            // And the card is usable by keyboard only and the sa11y check finds no violations
        }
    );
});
