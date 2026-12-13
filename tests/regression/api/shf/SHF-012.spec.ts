// Regression script for SHF-012 (API, through the Apex REST resources): Shift generation service: share new programs at once.
// Skeleton written by tools/generators/regression from the @card:SHF-012 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-012 Shift generation service: share new programs at once', () => {
    test.fixme(
        'Another coordinator can edit a program as soon as it is saved @card:SHF-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-012 @api @op:ShiftGeneration.saveProgramDraft
            // Given Chapters is off, and coordinators "Kim Diaz" and "Lee Park" with the "Portwood Coordinator" permission set group
            // And an active Requirement "General waiver" made by an admin
            // When "Kim Diaz" saves a new Program "Book Drive" with a Role "Sorter" that needs "General waiver"
            // And the queued sharing job runs
            // Then "Lee Park" can change "Book Drive", add a Shift to "Sorter", and link "General waiver" to "Sorter"
        }
    );
});
