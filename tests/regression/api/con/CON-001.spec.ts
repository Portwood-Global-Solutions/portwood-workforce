// Regression script for CON-001 (API, through the Apex REST resources): Find your way around the Console.
// Skeleton written by tools/generators/regression from the @card:CON-001 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-001 Find your way around the Console', () => {
    test.fixme("The Console in the org calls Portwood's live services @card:CON-001", { tag: '@api' }, async () => {
        // Tags: @card:CON-001 @api @ui
        // Given a scratch org with Portwood deployed and a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens "{{org}}/app/c__PW_Console#/"
        // Then the provider hands screens the client on the Apex REST transport, not the mock transport
        // And each call is a POST to "/services/apexrest/portwood/v1/console/<module>/<operation>" with the session's X-CSRF-Token header
        // And a POST to "/services/apexrest/portwood/v1/console/setup/noSuchOperation" answers 404 with label key "PW_Error_Not_Found", a plain message, and no technical detail
        // And no screen shows mock or sample answers
    });
});
