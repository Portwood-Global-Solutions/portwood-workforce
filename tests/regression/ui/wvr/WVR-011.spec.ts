// Regression script for WVR-011 (UI, through the screens): Sign the background check form on the portal.
// Skeleton written by tools/generators/regression from the @card:WVR-011 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-011 Sign the background check form on the portal', () => {
    test.fixme(
        'A volunteer signs the background check form from the consent email @card:WVR-011',
        { tag: '@ui' },
        async () => {
            // Tags: @card:WVR-011 @ui
            // Given "Cy Lane" has a Background Check for package "Driving Record" with Status "Consent Needed", and got the consent email (PW_Check_Consent_Request)
            // When Cy opens its link and signs in
            // Then the Waivers page lists "Background check form: Driving Record"
            // When she reads it, types her name, and taps Sign
            // Then the page says it is signed, and the check has its Authorization Form
        }
    );
});
