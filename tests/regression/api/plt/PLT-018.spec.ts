// Regression script for PLT-018 (API, through the Apex REST resources): Regression runs: personas open pages with no password prompt, and sign-in limits reset in scratch orgs.
// Skeleton written by tools/generators/regression from the @card:PLT-018 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-018 Regression runs: personas open pages with no password prompt, and sign-in limits reset in scratch orgs', () => {
    test.fixme(
        'A full regression run signs in more than 30 times in 15 minutes @card:PLT-018',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-018 @api @guest
            // Given a scratch org
            // When scripts ask for 40 portal sessions within 15 minutes from one runner
            // Then every session is made, the helper clearing the rate-limit buckets when a sign-in answers "PW_Error_Rate_Limited"
            // And no Apex setting, flag, or allow list changes the limit
        }
    );

    test.fixme('The limit reset refuses an org that is not a scratch org @card:PLT-018', { tag: '@api' }, async () => {
        // Tags: @card:PLT-018 @api @negative @security
        // Given an org alias that points at a sandbox or a production org
        // When the regression helper is asked to clear the rate-limit buckets there
        // Then it refuses before any query or delete, and says the org is not a scratch org
    });

    test.fixme(
        'Apex tests in a fresh scratch org run with Portwood admin access @card:PLT-018',
        { tag: '@api' },
        async () => {
            // Given a fresh scratch org with every package deployed and no permission set assigned to its own user
            // When ci:local or the regression runner starts the Apex tests there
            // Then the org's own user holds PW_Admin and PW_Demographics before the first test runs
            // And a test that reads in user mode as that user is not refused for lack of Portwood access
        }
    );
});
