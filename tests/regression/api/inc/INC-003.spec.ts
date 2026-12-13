// Regression script for INC-003 (API, through the Apex REST resources): Report and follow up an incident.
// Skeleton written by tools/generators/regression from the @card:INC-003 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-003 Report and follow up an incident', () => {
    test.fixme(
        'A coordinator reports an injury and the safety contact is told @card:INC-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-003 @api @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/incidents", starts Report an incident, answers only the required steps for an Injury with Severity "High" on Shift "Saturday Sort", and clicks the blue button on the review step
            // Then the incidents list shows the new Incident at the top with Severity "High" and Status "Open"
            // And one Incident is saved with Type "Injury" and Shift "Saturday Sort"
            // And a Message is logged for "Sam Safety" with Related Record ID set to the new Incident
        }
    );

    test.fixme('Follow-up notes keep their history @card:INC-003', { tag: '@api' }, async () => {
        // Tags: @card:INC-003 @api @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And an Incident "INC-A" with Status "Open"
        // And "Sam Safety" is signed in to the Console
        // When "Sam Safety" opens Incident "INC-A" at "#/incidents", adds the follow-up note "Called the volunteer.", sets Status "Investigating", and saves; then adds the note "Volunteer is back at work." and sets Status "Closed"
        // Then the incident shows both follow-up notes, newest first, each with its date and author
        // And the Status field history on Incident "INC-A" shows "Open" to "Investigating" to "Closed"
    });
});
