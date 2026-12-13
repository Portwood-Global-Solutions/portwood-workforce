// Regression script for SET-008 (API, through the Apex REST resources): Sample data loader: the job and the basic rules.
// Skeleton written by tools/generators/regression from the @card:SET-008 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-008 Sample data loader: the job and the basic rules', () => {
    test.fixme('The sample data job loads the plan in steps @card:SET-008', { tag: '@api' }, async () => {
        // Tags: @card:SET-008 @api
        // Given an admin and an org with no Portwood programs
        // When PW_SampleDataJob runs for the "Small" size with seed 42
        // Then each run inserts one step of records within normal limits and queues the next run
        // And parents are inserted before their children, so every parent rule points to a sample record
        // And running it again with seed 42 in a fresh org gives the same records
    });

    test.fixme('A failed step stops the job and is logged @card:SET-008', { tag: '@api' }, async () => {
        // Tags: @card:SET-008 @api @negative
        // Given a sample data job whose next step fails on a validation rule
        // When that step runs
        // Then the job queues no further run
        // And a PW_ErrorLog event names the object and the step
    });
});
