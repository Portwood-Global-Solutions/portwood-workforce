// Regression script for PLT-022 (API, through the Apex REST resources): Scan: no Schedulable class but the job runner.
// Skeleton written by tools/generators/regression from the @card:PLT-022 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-022 Scan: no Schedulable class but the job runner', () => {
    test.fixme(
        'A scheduled class that names other Portwood code fails the scan @card:PLT-022',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-022 @api @negative
            // Given a new class PW_NightlyThingJob that implements Schedulable
            // And a PW_ScheduledWork that names PW_ErrorLog
            // When the Code Analyzer scan runs with Portwood's custom checks
            // Then the scan fails, naming both classes and docs/build/job-catalog.md
            // And with PW_NightlyThingJob implementing PW_ScheduledJob and PW_ScheduledWork naming only PW_ScheduledJob, the scan passes
        }
    );

    test.fixme(
        'A readability check through UserRecordAccess fails the scan @card:PLT-022',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-022 @api @negative @security
            // Given a selector that keeps the Ids whose UserRecordAccess.HasReadAccess is true
            // When the Code Analyzer scan runs with Portwood's custom checks
            // Then the scan fails, naming the class and SECURITY.md
            // And a selector that checks the same Ids with a user-mode query of the records passes
        }
    );
});
