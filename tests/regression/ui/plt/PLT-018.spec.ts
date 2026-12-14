// Regression script for PLT-018 (UI, through the screens): Regression runs: personas open pages with no password prompt, and sign-in limits reset in scratch orgs.
// Skeleton written by tools/generators/regression from the @card:PLT-018 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-018 Regression runs: personas open pages with no password prompt, and sign-in limits reset in scratch orgs', () => {
    test.fixme('A persona opens a Console page with no password prompt @card:PLT-018', { tag: '@ui' }, async () => {
        // Tags: @card:PLT-018 @ui
        // Given the persona users exist in a scratch org
        // When a script opens the Console as "Casey Coordinator"
        // Then the Console's first page shows, not Change Your Password
        // And no password, session, or frontdoor link appears in the report, the console, or any file
    });
});
