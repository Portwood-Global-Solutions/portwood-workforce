// Regression script for SET-019 (UI, through the screens): Scheduled jobs: turn Portwood's jobs on, and stop them before an upgrade (A56).
// Skeleton written by tools/generators/regression from the @card:SET-019 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("SET-019 Scheduled jobs: turn Portwood's jobs on, and stop them before an upgrade (A56)", () => {
    test.fixme('An admin turns on every Portwood job @card:SET-019', { tag: '@ui' }, async () => {
        // Tags: @card:SET-019 @ui
        // Given an admin on Scheduled jobs, where every job is off
        // When the admin clicks Turn on all
        // Then every job shows as on, with its next run, in plain words
    });

    test.fixme(
        'An admin stops the jobs for an upgrade and turns the same ones back on @card:SET-019',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SET-019 @ui
            // Given an admin on Scheduled jobs, with PW_IdentityCleanupJob on and PW_HoursRollupJob off
            // When the admin clicks Stop all for an upgrade and confirms the question
            // Then every job shows as off
            // When the admin later clicks Turn them back on
            // Then PW_IdentityCleanupJob is on again and PW_HoursRollupJob is still off
        }
    );
});
