// Regression script for PLT-005 (API, through the Apex REST resources): Scratch orgs can make portal users.
// Skeleton written by tools/generators/regression from the @card:PLT-005 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-005 Scratch orgs can make portal users', () => {
    test.fixme('A fresh scratch org can make a portal user @card:PLT-005', { tag: '@api' }, async () => {
        // Tags: @card:PLT-005 @api @op:PortalIdentity.createPortalUsers
        // Given a scratch org made from config/project-scratch-def.json with Sign-In Mode Large
        // And an approved volunteer "Ana Ruiz" with an email
        // When an admin calls createPortalUsers for Ana
        // Then Ana has an active Experience Cloud user with the standard external profile
    });
});
