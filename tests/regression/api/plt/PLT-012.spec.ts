// Regression script for PLT-012 (API, through the Apex REST resources): Regression helpers: staff personas, sign-in as a named user, and portal sessions.
// Skeleton written by tools/generators/regression from the @card:PLT-012 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-012 Regression helpers: staff personas, sign-in as a named user, and portal sessions', () => {
    test.fixme('The regression runner makes a staff user for each persona @card:PLT-012', { tag: '@api' }, async () => {
        // Tags: @card:PLT-012 @api
        // Given a fresh scratch org with Portwood deployed
        // When the regression runner prepares the org
        // Then there is one active Standard user for each persona, "Sam Safety", "Casey Coordinator", "Adrian Admin", "Erin Events", "Lee Lead", and "Chris Chapter"
        // And each has exactly its own Portwood permission set group
        // And a second run makes no new users
    });

    test.fixme('A regression script acts as a named persona @card:PLT-012', { tag: '@api' }, async () => {
        // Tags: @card:PLT-012 @api
        // Given the persona users exist
        // When a script asks for "Casey Coordinator"
        // Then its requests run as that user, and a call only an admin may make is refused with "PW_Error_Not_Authorized"
        // And no username, session, or code appears in the report or the console
    });

    test.fixme(
        'A regression script gets a portal session from a magic link @card:PLT-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-012 @api @guest
            // Given a volunteer "Ava Reed" with an email address
            // When a script asks for a portal session for "Ava Reed"
            // Then it signs in through the magic link, reading the code from the test Messaging double, never from email
            // And portwood/v1 calls made with that session act for "Ava Reed" only
        }
    );
});
