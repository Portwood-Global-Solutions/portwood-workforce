// Regression script for SET-013 (API, through the Apex REST resources): Setup checks: provider requests need Change Data Capture.
// Skeleton written by tools/generators/regression from the @card:SET-013 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-013 Setup checks: provider requests need Change Data Capture', () => {
    test.fixme(
        'Provider requests are not ready when a request is still unsent after its first retry @card:SET-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-013 @api @op:Setup.verifySetupStep @negative
            // Given an admin
            // And the Payments slot uses the "Demo" adapter
            // And an Outgoing Provider Request saved an hour ago with Send Attempts 1 and Sent On blank
            // When the admin checks the ProviderRequests step
            // Then the answer is a SetupCheckResult for stepKey "ProviderRequests" with passed false
            // And its messageKey names a label that tells the admin to add Outgoing Provider Request in Setup, Change Data Capture
            // And getSetupStatus shows the step not done, with setupUrl "/lightning/setup/CdcObjectEnablement/home"
        }
    );

    test.fixme(
        'The provider requests step is done when no request is waiting @card:SET-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-013 @api @op:Setup.verifySetupStep
            // Given an admin
            // And the Payments slot uses the "Demo" adapter
            // And every Outgoing Provider Request has Sent On set
            // When the admin checks the ProviderRequests step
            // Then the answer is a SetupCheckResult for stepKey "ProviderRequests" with passed true
        }
    );
});
