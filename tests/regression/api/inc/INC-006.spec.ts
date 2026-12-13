// Regression script for INC-006 (API, through the Apex REST resources): Follow up an incident from its record.
// Skeleton written by tools/generators/regression from the @card:INC-006 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-006 Follow up an incident from its record', () => {
    test.fixme('A follow-up note is added @card:INC-006', { tag: '@api' }, async () => {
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

    test.fixme('Closing needs an outcome @card:INC-006', { tag: '@api' }, async () => {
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
});
