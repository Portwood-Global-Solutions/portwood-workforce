// Regression script for MIG-004 (UI, through the screens): Move from Volunteers for Salesforce.
// Skeleton written by tools/generators/regression from the @card:MIG-004 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-004 Move from Volunteers for Salesforce', () => {
    test.fixme('An org with V4S sees counts of jobs, shifts, and hours @card:MIG-004', { tag: '@ui' }, async () => {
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

    test.fixme('An org without V4S is told there is nothing to move @card:MIG-004', { tag: '@ui' }, async () => {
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

    test.fixme('The migration stages in batches @card:MIG-004', { tag: '@ui' }, async () => {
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

    test.fixme(
        'The V4S wizard reaches Start with required answers and the blue button only @card:MIG-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MIG-004 @ui @op:Import.stageV4sMigration
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And the org has Volunteers for Salesforce objects
            // When "Ada Admin" opens the Console at "#/v4s-migration", answers only the required steps, and clicks only the blue button
            // Then the wizard reaches Start and Import.stageV4sMigration was called
        }
    );

    test.fixme('Stop saves a V4S migration draft and reopening resumes it @card:MIG-004', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-004 @ui @op:Import.detectV4s @op:Import.stageV4sMigration
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" opens "#/v4s-migration", moves one step forward, clicks the red Stop button, and opens the wizard again
        // Then the wizard resumes on the step where "Ada Admin" stopped
        // And Back is a plain link, not a button
    });

    test.fixme(
        'The V4S wizard shows "not installed" in plain words on the step @card:MIG-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MIG-004 @ui @op:Import.stageV4sMigration @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And Import.stageV4sMigration is set to fail with "PW_Error_Mig_No_V4s"
            // When "Ada Admin" clicks Start in the wizard at "#/v4s-migration"
            // Then the step shows "Volunteers for Salesforce isn't installed in this org."
        }
    );

    test.fixme('The V4S wizard works by keyboard only @card:MIG-004', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-004 @ui @op:Import.detectV4s @op:Import.stageV4sMigration @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" opens the Console at "#/v4s-migration" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
