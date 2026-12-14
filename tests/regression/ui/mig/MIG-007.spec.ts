// Regression script for MIG-007 (UI, through the screens): Watch an import run and finish a move from Volunteers for Salesforce.
// Skeleton written by tools/generators/regression from the @card:MIG-007 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-007 Watch an import run and finish a move from Volunteers for Salesforce', () => {
    test.fixme('The import wizard shows the progress of a running import @card:MIG-007', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-007 @api @ui @op:Import.getImportBatch @op:Import.runImport
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "500-people.csv" with 500 rows of First Name, Last Name, and Email Address
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" imports "500-people.csv" at "#/import" with a trial first and clicks Import
        // Then the wizard shows rows done of 500, counting up while PW_ImportJob runs
        // And when the batch is Completed it shows 500 created and the undo deadline, and stops asking
    });

    test.fixme(
        'A Volunteers for Salesforce move starts with Start and opens in the import wizard @card:MIG-007',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MIG-007 @api @ui @op:Import.stageV4sMigration @op:Import.openStagedBatch
            // Given the default Portwood Settings
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
            // And "Ada Admin" is signed in to the Console
            // When "Ada Admin" opens the Console at "#/v4s-migration" and reaches the review step
            // Then the blue button says "Start"
            // And after Start, Open in the import wizard opens "#/import" on the staged batch at Match columns
        }
    );

    test.fixme('The 10-row trial runs while the next step loads @card:MIG-007', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-007 @ui @op:Import.runTrial
        // Given the default Portwood Settings
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with 25 rows of First Name, Last Name, and Email Address
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" reaches Try 10 rows at "#/import" and presses the blue button
        // Then the blue button shows it is working and ignores a second press
        // And the next step shows the 10 rows the trial made
    });
});
