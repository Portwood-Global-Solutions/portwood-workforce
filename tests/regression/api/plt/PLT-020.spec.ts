// Regression script for PLT-020 (API, through the Apex REST resources): The job catalog test leaves the org's own scheduled jobs alone.
// Skeleton written by tools/generators/regression from the @card:PLT-020 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("PLT-020 The job catalog test leaves the org's own scheduled jobs alone", () => {
    test.fixme(
        "The job catalog's tests pass whatever Portwood jobs the org already runs @card:PLT-020",
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-020 @api @negative
            // Given "Portwood: PW_ChapterSharingJob" and "Portwood: PW_IdentityCleanupJob" are scheduled in the org
            // When PW_JobCatalogTest runs
            // Then every test in it passes
            // And both jobs are still scheduled, with the same CronTrigger Ids and next run times
        }
    );
});
