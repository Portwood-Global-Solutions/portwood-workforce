// Regression script for PLT-019 (API, through the Apex REST resources): A shared check before showing a lookup's parent fields.
// Skeleton written by tools/generators/regression from the @card:PLT-019 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("PLT-019 A shared check before showing a lookup's parent fields", () => {
    test.fixme('A coordinator sees the names only of people they can open @card:PLT-019', { tag: '@api' }, async () => {
        // Tags: @card:PLT-019 @api @security
        // Given a coordinator "Casey Coordinator" who can read Payouts but not the Contact "Hidden Person"
        // And a Payout for "Hidden Person" and one for "Ana Ruiz", whom Casey can read
        // When an operation that lists those Payouts answers Casey through PW_ReadableRecords
        // Then Ana's row has her name and Hidden Person's row has a blank name
        // And both rows come back
    });
});
