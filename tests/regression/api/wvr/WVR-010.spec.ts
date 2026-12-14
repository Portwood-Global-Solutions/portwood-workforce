// Regression script for WVR-010 (API, through the Apex REST resources): Waiver service: sign the background check form for one check.
// Skeleton written by tools/generators/regression from the @card:WVR-010 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-010 Waiver service: sign the background check form for one check', () => {
    test.fixme('A volunteer signs the background check form for one check @card:WVR-010', { tag: '@api' }, async () => {
        // Tags: @card:WVR-010 @api @op:Waiver.signWaiver @security
        // Given the Active waiver "Background Check Authorization" has Series Code "background-check-authorization", the Background Check Form setting
        // And "Cy Lane" has a Background Check "BC-5" for package "Driving Record" with Status "Consent Needed"
        // And "Cy Lane" is signed in to the portal
        // When Cy calls Waiver.listWaiversToSign
        // Then the answer has "Background Check Authorization" with backgroundCheckId "BC-5" and checkPackage "Driving Record"
        // When Cy calls Waiver.signWaiver for it with backgroundCheckId "BC-5", her typed name, and the box checked
        // Then a Waiver Signature is saved for Cy, and "BC-5" has it as its Authorization Form, with Authorized On now
        // And "BC-5" is no longer in Cy's waivers to sign
    });

    test.fixme("Signing the form for someone else's check is refused @card:WVR-010", { tag: '@api' }, async () => {
        // Tags: @card:WVR-010 @api @op:Waiver.signWaiver @negative @security
        // Given the Active Background Check Form waiver
        // And "Ben Ortiz" has a Background Check "BC-7" with Status "Consent Needed"
        // And "Cy Lane" is signed in to the portal
        // When Cy calls Waiver.signWaiver for the form with backgroundCheckId "BC-7"
        // Then the call fails with "PW_Error_Not_Found"
        // And no Waiver Signature is saved, and "BC-7" has no Authorization Form
    });
});
