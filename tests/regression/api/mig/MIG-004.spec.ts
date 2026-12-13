// Regression script for MIG-004 (API, through the Apex REST resources): Move from Volunteers for Salesforce.
// Skeleton written by tools/generators/regression from the @card:MIG-004 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-004 Move from Volunteers for Salesforce', () => {
    test.fixme('An org with V4S sees counts of jobs, shifts, and hours @card:MIG-004', { tag: '@api' }, async () => {
        // Tags: @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" opens the Console at "#/v4s-migration"
        // Then the first step shows 4 jobs, 30 shifts, and 120 hours to move
    });

    test.fixme('An org without V4S is told there is nothing to move @card:MIG-004', { tag: '@api' }, async () => {
        // Tags: @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And the org does not have Volunteers for Salesforce
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" opens the Console at "#/v4s-migration"
        // Then the screen says Volunteers for Salesforce is not installed and there is nothing to move
        // And there is no Start button
    });

    test.fixme('The migration stages in batches @card:MIG-004', { tag: '@api' }, async () => {
        // Tags: @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" goes through the wizard at "#/v4s-migration" and clicks the blue Start button on the review step
        // Then the screen shows a staged Import Batch with 154 rows, ready to check and import
        // And an Import Batch with Source "Volunteers for Salesforce" is saved
    });
});
