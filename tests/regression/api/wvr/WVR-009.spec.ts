// Regression script for WVR-009 (API, through the Apex REST resources): Staff can open a signed waiver's PDF.
// Skeleton written by tools/generators/regression from the @card:WVR-009 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("WVR-009 Staff can open a signed waiver's PDF", () => {
    test.fixme("A coordinator opens a signed waiver's PDF @card:WVR-009", { tag: '@api' }, async () => {
        // Tags: @card:WVR-009 @api @op:Waiver.listSignedWaivers
        // Given "Ava Reed" signed the waiver "Food Bank Release" on the portal
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Waiver.listSignedWaivers for "Ava Reed" and opens the PDF link
        // Then the signed PDF downloads, and its name comes from a user-mode read
    });

    test.fixme(
        'Someone who cannot read the acceptance cannot open its PDF @card:WVR-009',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-009 @api @negative @security
            // Given "Ava Reed" signed the waiver "Food Bank Release" on the portal
            // And a staff user "Erin Events" with the "Portwood Event Staff" permission set group, who cannot read Waiver Acceptances
            // When "Erin Events" asks for the signed PDF's file through the API
            // Then the file is not found for that user
        }
    );
});
