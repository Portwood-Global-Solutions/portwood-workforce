// Regression script for SHF-013 (API, through the Apex REST resources): Program roles say whether they are for shifts or ongoing.
// Skeleton written by tools/generators/regression from the @card:SHF-013 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-013 Program roles say whether they are for shifts or ongoing', () => {
    test.fixme(
        'Each program role says whether it is for shifts or ongoing @card:SHF-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-013 @api @op:ShiftGeneration.listPrograms
            // Given a Program "Tutoring" with a Role "Weekly Tutor" of Kind "Ongoing" and a Role "Book Fair Helper" of Kind "Shift"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls ShiftGeneration.listPrograms
            // Then "Weekly Tutor" has kind "Ongoing" and "Book Fair Helper" has kind "Shift"
        }
    );
});
