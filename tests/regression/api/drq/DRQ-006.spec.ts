// Regression script for DRQ-006 (API, through the Apex REST resources): Data requests: finish anonymizing, and labels for every word shown.
// Skeleton written by tools/generators/regression from the @card:DRQ-006 scenarios in
// score/acceptance/drq.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('DRQ-006 Data requests: finish anonymizing, and labels for every word shown', () => {
    test.fixme(
        'Anonymizing a person leaves no name, email, or signature behind @card:DRQ-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:DRQ-006 @api @security
            // Given "Ava Reed" in the household Account "Reed Household", with a second data request she sent, and a signed waiver with ink and a PDF
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // When "Adrian Admin" anonymizes "Ava Reed"
            // Then the household Account is named with the Anonymized label, her other data request has no requester email, and the waiver keeps no ink image or PDF Id
            // And every word shown for her comes from a label
        }
    );

    test.fixme("A person's data export includes all their messages @card:DRQ-006", { tag: '@api' }, async () => {
        // Tags: @card:DRQ-006 @api @bulk
        // Given "Ava Reed" has 1200 Messages
        // When "Ava Reed" downloads her data from the portal
        // Then the export holds all 1200 Messages
    });
});
