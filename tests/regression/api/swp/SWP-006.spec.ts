// Regression script for SWP-006 (API, through the Apex REST resources): Swaps service: coverage waves and auto-fill score in bulk, and links open the shift.
// Skeleton written by tools/generators/regression from the @card:SWP-006 scenarios in
// score/acceptance/swp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SWP-006 Swaps service: coverage waves and auto-fill score in bulk, and links open the shift', () => {
    test.fixme('A coverage wave for 50 shifts scores them all in one call @card:SWP-006', { tag: '@api' }, async () => {
        // Tags: @card:SWP-006 @api @op:Swaps.sendCoverageWaves @system @bulk
        // Given 50 open Coverage Requests whose wait has passed, on 50 different Shifts
        // And 400 Active volunteers
        // When PW_CoverageWaveJob runs one batch
        // Then Matching.scoreForShifts is called once for the 50 shifts, and Messaging.sendTemplated once for every email
        // And the batch stays within 14 SOQL queries and 2 DML statements
    });

    test.fixme('A coverage email opens that shift on the portal @card:SWP-006', { tag: '@api' }, async () => {
        // Tags: @card:SWP-006 @api @op:Swaps.requestCoverage
        // Given the Portal Address is "https://volunteer.example.org"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Shift "Monday Sort" that starts on 2027-03-01 at 09:00 in the org's time zone
        // When "Casey Coordinator" calls Swaps.requestCoverage for "Monday Sort"
        // Then each PW_Cover_Needed email's claimLink is "https://volunteer.example.org/#/shifts?shift=" followed by the Id of "Monday Sort" and "&on=2027-03-01"
    });
});
