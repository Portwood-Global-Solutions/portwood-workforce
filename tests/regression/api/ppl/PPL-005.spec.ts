// Regression script for PPL-005 (API, through the Apex REST resources): People service: find staff users for pickers.
// Skeleton written by tools/generators/regression from the @card:PPL-005 scenarios in
// score/acceptance/ppl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PPL-005 People service: find staff users for pickers', () => {
    test.fixme('A coordinator finds staff users by name for a picker @card:PPL-005', { tag: '@api' }, async () => {
        // Tags: @card:PPL-005 @api @op:People.findStaffUsers
        // Given active staff users "Dana Lopez" and "Dan Ito", and an inactive staff user "Danielle Fox"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls People.findStaffUsers with search "Dan"
        // Then the answer is "Dan Ito" and "Dana Lopez", sorted by name, each with only its Id and name
    });

    test.fixme(
        'Portal, guest, and integration users never appear in the staff picker @card:PPL-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-005 @api @op:People.findStaffUsers @security
            // Given a portal user "Danny Volunteer", the site guest user, and an integration user "Dan Sync"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls People.findStaffUsers with search "Dan"
            // Then none of them is in the answer
        }
    );
});
