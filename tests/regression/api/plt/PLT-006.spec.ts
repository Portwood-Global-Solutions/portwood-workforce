// Regression script for PLT-006 (API, through the Apex REST resources): Bundled QR codes for tickets.
// Skeleton written by tools/generators/regression from the @card:PLT-006 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-006 Bundled QR codes for tickets', () => {
    test.fixme(
        'A ticket code becomes a QR code with nothing fetched from another site @card:PLT-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-006 @api
            // Given the built Console and portal bundles
            // When a page draws the QR code for ticket code "K7Q2M9XP"
            // Then the QR code reads back as "K7Q2M9XP"
            // And neither bundle requests the QR library, or anything else for it, from another origin
        }
    );
});
