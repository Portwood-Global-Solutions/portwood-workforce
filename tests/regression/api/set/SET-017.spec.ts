// Regression script for SET-017 (API, through the Apex REST resources): Seed: save guarded records past the guard, from scratch-only code.
// Skeleton written by tools/generators/regression from the @card:SET-017 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-017 Seed: save guarded records past the guard, from scratch-only code', () => {
    test.fixme(
        'The seed saves guarded records with their sampled statuses @card:SET-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-017 @api
            // Given a scratch org with Portwood and force-app/scratch-only deployed, including the triggers PW_BackgroundCheckGuard and PW_ExpenseClaimGuard
            // When the maintainer runs npm run seed with --reset
            // Then the load finishes, and the Background Checks and Expense Claims keep their sampled statuses
            // And a staff user with the "Portwood Safety Officer" permission set group still cannot change a check's Status straight on the record
        }
    );

    test.fixme(
        'Only the seed saves guarded records past the guard, and never from the package @card:SET-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-017 @api @security
            // Given the scratch-only class PW_SeedGuardedRecords is in the org
            // When a staff user without Modify All Data posts Background Checks to it
            // Then the answer is 403 and nothing is saved
            // When an admin posts Contacts to it
            // Then the answer is 400 and nothing is saved
            // And no file under force-app/core or force-app/portal holds PW_SeedGuardedRecords
        }
    );
});
