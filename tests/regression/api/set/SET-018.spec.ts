// Regression script for SET-018 (API, through the Apex REST resources): Setup service: list, schedule, and stop Portwood scheduled jobs (A56).
// Skeleton written by tools/generators/regression from the @card:SET-018 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-018 Setup service: list, schedule, and stop Portwood scheduled jobs (A56)', () => {
    test.fixme('An admin sees which Portwood jobs are scheduled @card:SET-018', { tag: '@api' }, async () => {
        // Tags: @card:SET-018 @api @op:Setup.listScheduledJobs
        // Given an admin
        // And the job catalog holds PW_IdentityCleanupJob, scheduled, and PW_HoursRollupJob, not scheduled
        // When the admin calls Setup.listScheduledJobs
        // Then the answer lists both jobs by class name, each with its cron expression
        // And PW_IdentityCleanupJob is scheduled with its next run, and PW_HoursRollupJob is not
        //   """
        //   ScheduledJobView = { className, cronExpression, scheduled, nextRunAt }
        //   """
    });

    test.fixme('An admin schedules a Portwood job @card:SET-018', { tag: '@api' }, async () => {
        // Tags: @card:SET-018 @api @op:Setup.scheduleJob
        // Given an admin and PW_HoursRollupJob, not scheduled
        // When the admin calls Setup.scheduleJob with className "PW_HoursRollupJob"
        // Then the answer shows it scheduled, with its next run
        // And it is scheduled as PW_ScheduledWork under the name "Portwood: PW_HoursRollupJob"
        // And calling Setup.scheduleJob for it again leaves that one schedule as it is
    });

    test.fixme('An admin stops every Portwood job before an upgrade @card:SET-018', { tag: '@api' }, async () => {
        // Tags: @card:SET-018 @api @op:Setup.stopAllJobs
        // Given an admin, and PW_IdentityCleanupJob and PW_HoursRollupJob scheduled
        // When the admin calls Setup.stopAllJobs
        // Then the answer lists both jobs, now stopped
        // And no Portwood job is scheduled, and jobs scheduled under another name are unchanged
    });

    test.fixme('A coordinator cannot stop Portwood jobs @card:SET-018', { tag: '@api' }, async () => {
        // Tags: @card:SET-018 @api @op:Setup.stopAllJobs @negative @security
        // Given "Casey Coordinator" with the "Portwood Coordinator" permission set group, and PW_IdentityCleanupJob scheduled
        // When Casey calls Setup.stopAllJobs
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And PW_IdentityCleanupJob is still scheduled
    });
});
