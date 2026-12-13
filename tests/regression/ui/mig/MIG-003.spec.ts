// Regression script for MIG-003 (UI, through the screens): Import volunteers from a spreadsheet.
// Skeleton written by tools/generators/regression from the @card:MIG-003 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-003 Import volunteers from a spreadsheet', () => {
    test.fixme('An admin imports 500 people with a trial first @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a CSV file "500-people.csv" with 500 rows of First Name, Last Name, and Email Address
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" opens the Console at "#/import", uploads "500-people.csv", accepts the guessed column matches, runs the 10-row trial, checks it, and clicks the blue button to import the rest
        // Then the wizard shows 10 rows created by the trial and then the progress of the rest
        // And after the job finishes 500 new Contacts exist and the Import Batch has Status "Completed"
    });

    test.fixme('Rows with a bad email are listed and skipped @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a CSV file "mixed.csv" with 20 rows where rows 4 and 9 have the email "not-an-email"
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" imports "mixed.csv" through the wizard at "#/import"
        // Then the wizard lists rows 4 and 9 with the column "Email Address" and a plain-words problem
        // And 18 Contacts are created and rows 4 and 9 have Status "Problem"
    });

    test.fixme('Undo removes only what the batch created @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "people.csv" was imported through the wizard, creating 24 Contacts and updating "Ava Reed"
        // And a Contact "Zed Other" created by hand after the import
        // When "Ada Admin" clicks Undo this import on the finished step of the wizard and confirms
        // Then the 24 created Contacts are gone and "Ava Reed" has her old values back
        // And Contact "Zed Other" still exists
    });

    test.fixme(
        'The import wizard reaches Import with required answers and the blue button only @card:MIG-003',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MIG-003 @ui @op:Import.stageFile
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And "Ada Admin" is signed in to the Console
            // When "Ada Admin" opens the Console at "#/import", answers only the required steps, and clicks only the blue button
            // Then the wizard reaches the Import step and Import.stageFile was called
        }
    );

    test.fixme('Stop saves an import draft and reopening resumes it @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "Ada Admin" is signed in to the Console
        // When "Ada Admin" uploads "people.csv" at "#/import", clicks the red Stop button, and opens the import wizard again
        // Then the wizard resumes at the Match columns step with the file still staged
        // And Back is a plain link, not a button
    });

    test.fixme('The import wizard shows refusals in plain words @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @ui @op:Import.runImport @op:Import.saveMapping @op:Import.stageFile @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And these cases, each tried on its own:
        //   | operation   | labelKey                     | message                                                   |
        //   | stageFile   | PW_Error_Mig_Bad_File        | We couldn't read that file. Save it as CSV and try again. |
        //   | stageFile   | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.   |
        //   | saveMapping | PW_Error_Not_Found           | We couldn't find that. It may have been removed.          |
        //   | saveMapping | PW_Error_Mig_No_Email_Column | Match a column to Email so Portwood can find people.      |
        //   | runImport   | PW_Error_Mig_Trial_First     | Try 10 rows first, then run the rest.                     |
        // And Import.the case's operation is set to fail with the case's labelKey
        // When "Ada Admin" goes through the import wizard until it calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The import wizard works by keyboard only @card:MIG-003', { tag: '@ui' }, async () => {
        // Tags: @card:MIG-003 @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" opens the Console at "#/import" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
