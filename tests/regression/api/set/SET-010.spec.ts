// Regression script for SET-010 (API, through the Apex REST resources): Sample data loader: planned counts and the Load button.
// Skeleton written by tools/generators/regression from the @card:SET-010 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-010 Sample data loader: planned counts and the Load button', () => {
    test.fixme(
        'Load realistic sample programs, shifts, volunteers, and hours through the sample data generator @card:SET-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-010 @api @op:Setup.loadSampleData
            // Given an admin
            // And the org has no Portwood programs
            // When the admin loads the "Small" sample data
            // Then the answer is the number of records that will be loaded, greater than 0
            // And PW_SampleDataJob is queued
            // And when the job finishes, the org has sample programs with roles, upcoming shifts, volunteers, and approved hours
            // And every sample record follows the sample-data plan
            //   """
            //   score/model/generated/sample-data-plan.json
            //   """
            // And the call stays within 4 SOQL queries, 2 DML statements, and 1000 ms of CPU
        }
    );

    test.fixme('The planned count matches what the job loads @card:SET-010', { tag: '@api' }, async () => {
        // Tags: @card:SET-010 @api @op:Setup.loadSampleData
        // Given an admin in a fresh org
        // When the admin loads the "Small" sample data and the job finishes
        // Then the number of sample records loaded matches the answer, give or take records a rule leaves blank
        // And loading again while a sample data job is still running is refused with "PW_Error_Validation"
    });
});
