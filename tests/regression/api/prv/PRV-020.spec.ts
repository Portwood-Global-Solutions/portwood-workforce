// Regression script for PRV-020 (API, through the Apex REST resources): Background checks: record the signed form on its own check.
// Skeleton written by tools/generators/regression from the @card:PRV-020 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-020 Background checks: record the signed form on its own check', () => {
    test.fixme(
        'A signed background check form is recorded on its own check only @card:PRV-020',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-020 @api @op:ProviderSlots.recordCheckConsent @system @security
            // Given "Cy Lane" has Background Checks "BC-5" (package "Driving Record") and "BC-6" (package "Basic"), both with Status "Consent Needed"
            // And "Ben Ortiz" has a Background Check "BC-7" with Status "Consent Needed"
            // And "Cy Lane" signed the Background Check Form, saved as Waiver Signature "WS-1"
            // When the system calls ProviderSlots.recordCheckConsent for "BC-5" and for "BC-7", each with "Cy Lane" and "WS-1"
            // Then "BC-5" has Authorization Form "WS-1" and Authorized On now, and its Status is still "Consent Needed"
            // And the row for "BC-7" has errorKey "PW_Error_Not_Found", and "BC-7" is unchanged
            // And "BC-6" has no Authorization Form
        }
    );
});
