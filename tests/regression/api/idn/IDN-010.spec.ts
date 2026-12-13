// Regression script for IDN-010 (API, through the Apex REST resources): Find people for portal sign-ins by name.
// Skeleton written by tools/generators/regression from the @card:IDN-010 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-010 Find people for portal sign-ins by name', () => {
    test.fixme('Portal access finds people by part of a name @card:IDN-010', { tag: '@api' }, async () => {
        // Tags: @card:IDN-010 @api @op:People.listPeople
        // Given an admin with the PW_Admin permission set group
        // And Active volunteers "Ana Ruiz" and "Ana Lopez" and "Ben Cole"
        // When the admin calls People.listPeople with search text "Ana R"
        // Then the answer lists "Ana Ruiz" and not "Ana Lopez" or "Ben Cole"
    });
});
