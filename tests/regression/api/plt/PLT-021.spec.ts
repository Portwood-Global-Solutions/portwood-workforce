// Regression script for PLT-021 (API, through the Apex REST resources): One runner schedules every Portwood job, so a scheduled job holds no other code.
// Skeleton written by tools/generators/regression from the @card:PLT-021 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-021 One runner schedules every Portwood job, so a scheduled job holds no other code', () => {
    test.fixme('A deploy goes through while Portwood jobs are scheduled @card:PLT-021', { tag: '@api' }, async () => {
        // Tags: @card:PLT-021 @api
        // Given "Portwood: PW_IdentityCleanupJob" and "Portwood: PW_HoursRollupJob" are scheduled through the job catalog
        // And PW_HoursRollupJob is not converted yet, so it is still Schedulable
        // When PW_IdentityCleanupJob, PW_HoursRollupJob, PW_HoursServices, PW_IdentitySystem, and PW_JobCatalog are deployed again
        // Then the deploy succeeds
        // And both jobs are still scheduled with the same CronTrigger Ids, and each CronTrigger runs PW_ScheduledWork
    });

    test.fixme('A scheduled job whose class is gone stops itself @card:PLT-021', { tag: '@api' }, async () => {
        // Tags: @card:PLT-021 @api @negative
        // Given PW_ScheduledWork is scheduled as "Portwood: PW_NoSuchJob" for the class "PW_NoSuchJob"
        // When it runs
        // Then its CronTrigger is gone
        // And the failure names PW_NoSuchJob, and every other scheduled job is still there
    });
});
