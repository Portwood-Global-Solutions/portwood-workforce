// Regression script for SET-012 (API, through the Apex REST resources): Setup service: say when a settings save is done.
// Skeleton written by tools/generators/regression from the @card:SET-012 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-012 Setup service: say when a settings save is done', () => {
    test.fixme('A settings save says when it is saved or why it failed @card:SET-012', { tag: '@api' }, async () => {
        // Tags: @card:SET-012 @api @op:Setup.getSettingsSaveStatus
        // Given an admin who saved a setting change and got a deploymentId
        // When the admin asks for the save's status
        // Then the answer has state "Saving" while no Portwood Error Log entry has that deploymentId as its Context ID
        // And it has state "Saved" once the deployment's callback writes an INFO entry for it
        // And it has state "Failed" with messageKey "PW_Error_Set_Save_Failed" once the callback writes an ERROR entry for it
        // And the call stays within 1 SOQL query and 0 DML statements
    });
});
