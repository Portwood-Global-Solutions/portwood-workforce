// Regression script for MIG-001 (API, through the Apex REST resources): Import service: sheets.
// Skeleton written by tools/generators/regression from the @card:MIG-001 scenarios in
// score/acceptance/mig.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MIG-001 Import service: sheets', () => {
    test.fixme(
        'Read a spreadsheet, guess the column matches, and count likely duplicates @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.stageFile
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And 3 of the 25 rows in "people.csv" have the email address of an existing Contact
            // When "Ada Admin" calls Import.stageFile with:
            //   """json
            //   { "upload": { "kind": "Volunteers", "file": { "fileName": "people.csv", "fileBase64": "{base64 of people.csv}" } } }
            //   """
            // Then the call succeeds and returns an ImportPreview with rowCount 25 and likelyDuplicates 3
            // And the column "Email Address" has targetField "Email" and three sampleValues
            // And the column "Skills" has no targetField
            // And one Import Batch (PW_Import_Batch__c) is saved with Source "Spreadsheet" and a File ID
            // And 25 Import Rows (PW_Import_Row__c) are saved under it with Status "Pending"
            // And no Contact was created or changed
        }
    );

    test.fixme(
        "Stage file is refused: We couldn't read that file. Save it as CSV and try again @card:MIG-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.stageFile @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // When "Ada Admin" calls Import.stageFile with kind "Volunteers" and a file "people.xlsx" whose content is not text
            // Then the call is refused with "PW_Error_Mig_Bad_File"
            // And no Import Batch is saved
        }
    );

    test.fixme(
        'Stage file is refused when the file name or kind is missing @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.stageFile @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // When "Ada Admin" calls Import.stageFile with kind "Volunteers" and a blank fileName
            // Then the call is refused with "PW_Error_Validation"
            // And no Import Batch is saved
        }
    );

    test.fixme('Stage file runs in user mode @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.stageFile @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Import.stageFile with "people.csv"
        // Then the call is refused
        // And no Import Batch is saved
    });

    test.fixme('Save the column matches and what to do with duplicates @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.saveMapping
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "people.csv" was staged as Import Batch "Spring Import"
        // When "Ada Admin" calls Import.saveMapping with:
        //   """json
        //   {
        //     "mapping": {
        //       "batchId": "{Import Batch Spring Import}",
        //       "columns": [
        //         { "column": "First Name", "targetField": "FirstName", "sampleValues": [] },
        //         { "column": "Last Name", "targetField": "LastName", "sampleValues": [] },
        //         { "column": "Email Address", "targetField": "Email", "sampleValues": [] },
        //         { "column": "Mobile", "targetField": "MobilePhone", "sampleValues": [] },
        //         { "column": "Skills", "sampleValues": [] }
        //       ],
        //       "duplicateAction": "Update Existing"
        //     }
        //   }
        //   """
        // Then the call succeeds and returns an ImportPreview for the batch
        // And Import Batch "Spring Import" has Status "Mapped" and its Field Mapping (PW_Mapping_Json__c) holds the four matched columns and "Update Existing"
    });

    test.fixme(
        'Save mapping is refused: Match a column to Email so Portwood can find people @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.saveMapping @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And "people.csv" was staged as Import Batch "Spring Import"
            // When "Ada Admin" calls Import.saveMapping for "Spring Import" with First Name and Last Name matched and no column matched to Email
            // Then the call is refused with "PW_Error_Mig_No_Email_Column"
            // And Import Batch "Spring Import" still has Status "Draft"
        }
    );

    test.fixme('Save mapping is refused for a batch that does not exist @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.saveMapping @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" calls Import.saveMapping with the Id of a deleted Import Batch
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme('Import the first 10 rows so the admin can check them @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.runTrial
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "people.csv" was staged and mapped as Import Batch "Spring Import" with duplicateAction "Update Existing"
        // And 1 of the first 10 rows has the email address of the existing Contact "Ava Reed"
        // When "Ada Admin" calls Import.runTrial with:
        //   """json
        //   { "batchId": "{Import Batch Spring Import}" }
        //   """
        // Then the call succeeds and returns an ImportRunResult with created 9, updated 1, skipped 0, and failed 0
        // And rows 1 to 10 have Status "Imported" and a Record ID; rows 11 to 25 still have Status "Pending"
        // And 9 new Contacts exist and Contact "Ava Reed" has the Mobile from the file
    });

    test.fixme('Run trial is refused for a batch that does not exist @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.runTrial @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" calls Import.runTrial with the Id of a deleted Import Batch
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'Import the rest in the background, with triggers bypassed and rollups rebuilt after @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.importChunk @op:Import.runImport @system
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And "people.csv" was staged, mapped, and trialed as Import Batch "Spring Import"
            // When "Ada Admin" calls Import.runImport with:
            //   """json
            //   { "batchId": "{Import Batch Spring Import}" }
            //   """
            // Then the call succeeds and returns an ImportRunResult whose status means the import is running
            // And PW_ImportJob is queued for Import Batch "Spring Import"
            // And after PW_ImportJob finishes, all 25 rows have Status "Imported" and Import Batch "Spring Import" has Status "Completed" and a Completed At
            // And Portwood Trigger Setting Bypass All Triggers is back to what it was before the import
            // And Contact roll-up fields (Lifetime Hours, Shifts Completed) are rebuilt for the imported people
        }
    );

    test.fixme(
        'Run import is refused: Try 10 rows first, then run the rest @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.runImport @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And "people.csv" was staged and mapped as Import Batch "Spring Import" with no trial run
            // When "Ada Admin" calls Import.runImport for "Spring Import"
            // Then the call is refused with "PW_Error_Mig_Trial_First"
            // And no Contact was created
        }
    );

    test.fixme('Run import is refused for a batch that does not exist @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.runImport @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" calls Import.runImport with the Id of a deleted Import Batch
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme("Import one chunk of rows (the batch job's work) @card:MIG-001", { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.importChunk @system
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "people.csv" was staged, mapped, and trialed as Import Batch "Spring Import"
        // And row 12 has the email "not-an-email"
        // When the system calls Import.importChunk with the Import Batch Id and the Ids of rows 11 to 25
        // Then the call returns an ImportRunResult with created 14 and failed 1
        // And row 12 has Status "Problem" and a Problem that says the email is not valid
        // And the other 14 rows have Status "Imported" and a Record ID
    });

    test.fixme('Import chunk is refused for more than 200 rows @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.importChunk @system @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a staged and mapped Import Batch with 201 rows
        // When the system calls Import.importChunk with all 201 row Ids
        // Then the call is refused with "PW_Error_Too_Many"
        // And every row still has Status "Pending"
    });

    test.fixme('Import 200 rows in one chunk @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.importChunk @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a staged, mapped, and trialed Import Batch with 210 people rows
        // When the system calls Import.importChunk with the Ids of the 200 rows still pending
        // Then 200 Contacts are created
        // And the call uses at most 10 SOQL queries, 8 DML statements, and 9000 ms of CPU
    });

    test.fixme('The import job handles 200 rows in one batch @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.importChunk @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And a staged, mapped, and trialed Import Batch with 410 people rows
        // When PW_ImportJob runs one batch of 200
        // Then the batch stays within the budget of Import.importChunk
        // And 200 more rows have Status "Imported"
    });

    test.fixme(
        'Remove every record one batch created and restore what it updated @card:MIG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MIG-001 @api @op:Import.undoImport
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
            // And a CSV file "people.csv" with these columns and 25 rows:
            //   """
            //   First Name,Last Name,Email Address,Mobile,Skills
            //   """
            // And "people.csv" was fully imported as Import Batch "Spring Import" a few minutes ago
            // And the import created 24 Contacts and updated the Mobile on Contact "Ava Reed"
            // And the Import Row for "Ava Reed" has What It Did "Updated" and Values Before (PW_Before_Json__c) holding her old Mobile
            // And a Contact "Zed Other" that was not part of the import
            // When "Ada Admin" calls Import.undoImport with:
            //   """json
            //   { "batchId": "{Import Batch Spring Import}" }
            //   """
            // Then the call succeeds and returns an ImportRunResult with status "Undone"
            // And the 24 Contacts the batch created no longer exist
            // And Contact "Ava Reed" has the Mobile she had before the import
            // And Contact "Zed Other" is unchanged
            // And Import Batch "Spring Import" has Status "Undone"
        }
    );

    test.fixme('Undo import is refused when the undo window has passed @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.undoImport @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // And "people.csv" was fully imported as Import Batch "Spring Import" and its undoUntil time has passed
        // When "Ada Admin" calls Import.undoImport for "Spring Import"
        // Then the call is refused with "PW_Error_Mig_Undo_Expired"
        // And the imported Contacts still exist
    });

    test.fixme('Undo import is refused for a batch that does not exist @card:MIG-001', { tag: '@api' }, async () => {
        // Tags: @card:MIG-001 @api @op:Import.undoImport @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Ada Admin" with the "Portwood Admin" permission set group
        // And a CSV file "people.csv" with these columns and 25 rows:
        //   """
        //   First Name,Last Name,Email Address,Mobile,Skills
        //   """
        // When "Ada Admin" calls Import.undoImport with the Id of a deleted Import Batch
        // Then the call is refused with "PW_Error_Not_Found"
    });
});
