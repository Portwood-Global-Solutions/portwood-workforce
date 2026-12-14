// Regression script for MIG-006 (API, through the Apex REST resources): Import service: batch progress, a staged batch, and the row limit.
// Skeleton written by tools/generators/regression from the @card:MIG-006 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-006 Import service: batch progress, a staged batch, and the row limit', () => {
    test.fixme('See how far an import has got while it runs @card:MIG-006', { tag: '@api' }, async () => {
        // Tags: @card:MIG-006 @api @op:Import.getImportBatch
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And an Import Batch "Spring Import" with Status "Importing" and 500 rows: 200 Imported, 3 Problem, 1 Skipped, and 296 Pending
        // When "Ada Admin" calls Import.getImportBatch with its Id
        // Then the answer has status "Importing", rowCount 500, rowsDone 204, created 200, failed 3, and skipped 1
        // And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU
    });

    test.fixme('Open a staged batch in the import wizard @card:MIG-006', { tag: '@api' }, async () => {
        // Tags: @card:MIG-006 @api @op:Import.openStagedBatch
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
        // And "Ada Admin" staged the Volunteers for Salesforce move as Import Batch "V4S Move" with Status "Mapped"
        // When "Ada Admin" calls Import.openStagedBatch with its Id
        // Then the answer is the batch's ImportPreview, with status "Mapped", its row count, and its saved column matches
    });

    test.fixme('A batch that already ran cannot be opened again @card:MIG-006', { tag: '@api' }, async () => {
        // Tags: @card:MIG-006 @api @op:Import.openStagedBatch @negative
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And an Import Batch "Spring Import" with Status "Completed"
        // When "Ada Admin" calls Import.openStagedBatch with its Id
        // Then the call is refused with "PW_Error_Mig_Already_Run"
    });

    test.fixme(
        'A file with more than 5,000 rows is refused with its own message @card:MIG-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-006 @api @op:Import.stageFile @negative
            // Given the default Portwood Settings
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "big.csv" with 5,001 rows of First Name, Last Name, and Email Address
            // When "Ada Admin" calls Import.stageFile with "big.csv"
            // Then the call is refused with "PW_Error_Mig_Too_Many_Rows"
            // And no Import Batch was made
        }
    );

    test.fixme('A 2 MB file of 5,000 rows stages within budget @card:MIG-006', { tag: '@api' }, async () => {
        // Tags: @card:MIG-006 @api @op:Import.stageFile @bulk
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "full.csv" of just under 2 MB with 5,000 rows of First Name, Last Name, Email Address, Mobile, and Skills
        // When "Ada Admin" calls Import.stageFile with "full.csv"
        // Then the answer has rowCount 5000
        // And the call stays within 3 SOQL queries, 3 DML statements, and 9000 ms of CPU
    });
});
