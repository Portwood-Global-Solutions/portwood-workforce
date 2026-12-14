# Acceptance scenarios for the Migration and import module (MIG).
# Contract: score/contracts/import.yaml. Cards: score/tasks/mig.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:mig
Feature: Import from a spreadsheet and move from Volunteers for Salesforce
  An admin brings people, hours, and shifts in from a spreadsheet: upload it, match the columns,
  try 10 rows first, then import the rest in the background. One click undoes a batch. Portwood
  also finds Volunteers for Salesforce data with describe checks only and stages its move.

  # ---------------------------------------------------------------------------
  # MIG-001: Sheets part (PW_ImportSheetsService)
  # ---------------------------------------------------------------------------

  @card:MIG-001 @api @op:Import.stageFile
  Scenario: Read a spreadsheet, guess the column matches, and count likely duplicates
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And 3 of the 25 rows in "people.csv" have the email address of an existing Contact
    When "Ada Admin" calls Import.stageFile with:
      """json
      { "upload": { "kind": "Volunteers", "file": { "fileName": "people.csv", "fileBase64": "{base64 of people.csv}" } } }
      """
    Then the call succeeds and returns an ImportPreview with rowCount 25 and likelyDuplicates 3
    And the column "Email Address" has targetField "Email" and three sampleValues
    And the column "Skills" has no targetField
    And one Import Batch (PW_Import_Batch__c) is saved with Source "Spreadsheet" and a File ID
    And 25 Import Rows (PW_Import_Row__c) are saved under it with Status "Pending"
    And no Contact was created or changed

  @card:MIG-001 @api @op:Import.stageFile @negative
  Scenario: Stage file is refused: We couldn't read that file. Save it as CSV and try again
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.stageFile with kind "Volunteers" and a file "people.xlsx" whose content is not text
    Then the call is refused with "PW_Error_Mig_Bad_File"
    And no Import Batch is saved

  @card:MIG-001 @api @op:Import.stageFile @negative
  Scenario: Stage file is refused when the file name or kind is missing
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.stageFile with kind "Volunteers" and a blank fileName
    Then the call is refused with "PW_Error_Validation"
    And no Import Batch is saved

  @card:MIG-001 @api @op:Import.stageFile @negative @security
  Scenario: Stage file runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Import.stageFile with "people.csv"
    Then the call is refused
    And the refusal comes from class access: only Portwood Admin's set has PW_ConsoleImportResource (score/permissions/contracts.yaml), so no Portwood code runs
    And no Import Batch is saved

  @card:MIG-001 @api @op:Import.saveMapping
  Scenario: Save the column matches and what to do with duplicates
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged as Import Batch "Spring Import"
    When "Ada Admin" calls Import.saveMapping with:
      """json
      {
        "mapping": {
          "batchId": "{Import Batch Spring Import}",
          "columns": [
            { "column": "First Name", "targetField": "FirstName", "sampleValues": [] },
            { "column": "Last Name", "targetField": "LastName", "sampleValues": [] },
            { "column": "Email Address", "targetField": "Email", "sampleValues": [] },
            { "column": "Mobile", "targetField": "MobilePhone", "sampleValues": [] },
            { "column": "Skills", "sampleValues": [] }
          ],
          "duplicateAction": "Update Existing"
        }
      }
      """
    Then the call succeeds and returns an ImportPreview for the batch
    And Import Batch "Spring Import" has Status "Mapped" and its Field Mapping (PW_Mapping_Json__c) holds the four matched columns and "Update Existing"

  @card:MIG-001 @api @op:Import.saveMapping @negative
  Scenario: Save mapping is refused: Match a column to Email so Portwood can find people
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged as Import Batch "Spring Import"
    When "Ada Admin" calls Import.saveMapping for "Spring Import" with First Name and Last Name matched and no column matched to Email
    Then the call is refused with "PW_Error_Mig_No_Email_Column"
    And Import Batch "Spring Import" still has Status "Draft"

  @card:MIG-001 @api @op:Import.saveMapping @negative
  Scenario: Save mapping is refused for a batch that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.saveMapping with the Id of a deleted Import Batch
    Then the call is refused with "PW_Error_Not_Found"

  @card:MIG-001 @api @op:Import.runTrial
  Scenario: Import the first 10 rows so the admin can check them
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged and mapped as Import Batch "Spring Import" with duplicateAction "Update Existing"
    And 1 of the first 10 rows has the email address of the existing Contact "Ava Reed"
    When "Ada Admin" calls Import.runTrial with:
      """json
      { "batchId": "{Import Batch Spring Import}" }
      """
    Then the call succeeds and returns an ImportRunResult with created 9, updated 1, skipped 0, and failed 0
    And rows 1 to 10 have Status "Imported" and a Record ID; rows 11 to 25 still have Status "Pending"
    And 9 new Contacts exist and Contact "Ava Reed" has the Mobile from the file

  @card:MIG-001 @api @op:Import.runTrial @negative
  Scenario: Run trial is refused for a batch that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.runTrial with the Id of a deleted Import Batch
    Then the call is refused with "PW_Error_Not_Found"

  @card:MIG-001 @api @op:Import.importChunk @op:Import.runImport @system
  Scenario: Import the rest in the background, with triggers bypassed and rollups rebuilt after
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged, mapped, and trialed as Import Batch "Spring Import"
    When "Ada Admin" calls Import.runImport with:
      """json
      { "batchId": "{Import Batch Spring Import}" }
      """
    Then the call succeeds and returns an ImportRunResult whose status means the import is running
    And PW_ImportJob is queued for Import Batch "Spring Import"
    And after PW_ImportJob finishes, all 25 rows have Status "Imported" and Import Batch "Spring Import" has Status "Completed" and a Completed At
    And Portwood Trigger Setting Bypass All Triggers is back to what it was before the import
    And Contact roll-up fields (Lifetime Hours, Shifts Completed) are rebuilt for the imported people

  @card:MIG-001 @api @op:Import.runImport @negative
  Scenario: Run import is refused: Try 10 rows first, then run the rest
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged and mapped as Import Batch "Spring Import" with no trial run
    When "Ada Admin" calls Import.runImport for "Spring Import"
    Then the call is refused with "PW_Error_Mig_Trial_First"
    And no Contact was created

  @card:MIG-001 @api @op:Import.runImport @negative
  Scenario: Run import is refused for a batch that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.runImport with the Id of a deleted Import Batch
    Then the call is refused with "PW_Error_Not_Found"

  @card:MIG-001 @api @op:Import.importChunk @system
  Scenario: Import one chunk of rows (the batch job's work)
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was staged, mapped, and trialed as Import Batch "Spring Import"
    And row 12 has the email "not-an-email"
    When the system calls Import.importChunk with the Import Batch Id and the Ids of rows 11 to 25
    Then the call returns an ImportRunResult with created 14 and failed 1
    And row 12 has Status "Problem" and a Problem that says the email is not valid
    And the other 14 rows have Status "Imported" and a Record ID

  @card:MIG-001 @api @op:Import.importChunk @system @negative
  Scenario: Import chunk is refused for more than 200 rows
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a staged and mapped Import Batch with 201 rows
    When the system calls Import.importChunk with all 201 row Ids
    Then the call is refused with "PW_Error_Too_Many"
    And every row still has Status "Pending"

  @card:MIG-001 @api @op:Import.importChunk @system @bulk
  Scenario: Import 200 rows in one chunk
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a staged, mapped, and trialed Import Batch with 210 people rows
    When the system calls Import.importChunk with the Ids of the 200 rows still pending
    Then 200 Contacts are created
    And the call uses at most 14 SOQL queries, 10 DML statements, and 9000 ms of CPU

  @card:MIG-001 @api @op:Import.importChunk @system @bulk
  Scenario: The import job handles 200 rows in one batch
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a staged, mapped, and trialed Import Batch with 410 people rows
    When PW_ImportJob runs one batch of 200
    Then the batch stays within the budget of Import.importChunk
    And 200 more rows have Status "Imported"

  @card:MIG-001 @api @op:Import.undoImport
  Scenario: Remove every record one batch created and restore what it updated
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was fully imported as Import Batch "Spring Import" a few minutes ago
    And the import created 24 Contacts and updated the Mobile on Contact "Ava Reed"
    And the Import Row for "Ava Reed" has What It Did "Updated" and Values Before (PW_Before_Json__c) holding her old Mobile
    And a Contact "Zed Other" that was not part of the import
    When "Ada Admin" calls Import.undoImport with:
      """json
      { "batchId": "{Import Batch Spring Import}" }
      """
    Then the call succeeds and returns an ImportRunResult with status "Undone"
    And the 24 Contacts the batch created no longer exist
    And Contact "Ava Reed" has the Mobile she had before the import
    And Contact "Zed Other" is unchanged
    And Import Batch "Spring Import" has Status "Undone"

  @card:MIG-001 @api @op:Import.undoImport @negative
  Scenario: Undo import is refused when the undo window has passed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was fully imported as Import Batch "Spring Import" and its undoUntil time has passed
    When "Ada Admin" calls Import.undoImport for "Spring Import"
    Then the call is refused with "PW_Error_Mig_Undo_Expired"
    And the imported Contacts still exist

  @card:MIG-001 @api @op:Import.undoImport @negative
  Scenario: Undo import is refused for a batch that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" calls Import.undoImport with the Id of a deleted Import Batch
    Then the call is refused with "PW_Error_Not_Found"

  # ---------------------------------------------------------------------------
  # MIG-002: V4s part (PW_ImportV4sService)
  # ---------------------------------------------------------------------------

  @card:MIG-002 @api @op:Import.detectV4s
  Scenario: Check whether Volunteers for Salesforce is installed and count its records, with describe checks only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, 120 hours records, and 50 volunteers
    When "Ada Admin" calls Import.detectV4s
    Then the call succeeds and returns a V4sDetection with installed true, jobs 4, shifts 30, hours 120, and volunteers 50
    And the Portwood code holds no compile-time reference to any Volunteers for Salesforce type

  @card:MIG-002 @api @op:Import.detectV4s
  Scenario: Detect V4S in an org without it
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org does not have Volunteers for Salesforce
    When "Ada Admin" calls Import.detectV4s
    Then the call succeeds and returns a V4sDetection with installed false and every count 0

  @card:MIG-002 @api @op:Import.detectV4s @negative @security
  Scenario: Detect V4S runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Import.detectV4s
    Then the call is refused
    And the refusal comes from class access: only Portwood Admin's set has PW_ConsoleImportResource (score/permissions/contracts.yaml), so no Portwood code runs

  @card:MIG-002 @api @op:Import.detectV4s @bulk
  Scenario: Detect V4S with 200 records of each kind stays in budget
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects with 200 jobs, 200 shifts, and 200 hours records
    When "Ada Admin" calls Import.detectV4s
    Then the call uses at most 4 SOQL queries, 0 DML statements, and 1500 ms of CPU

  @card:MIG-002 @api @op:Import.stageV4sMigration
  Scenario: Stage a migration of V4S jobs, shifts, and hours to Portwood objects
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
    When "Ada Admin" calls Import.stageV4sMigration
    Then the call succeeds and returns an ImportPreview with kind "Volunteers for Salesforce" and rowCount 154
    And one Import Batch is saved with Source "Volunteers for Salesforce"
    And 154 Import Rows are saved under it with Status "Pending"
    And no Program, Role, Shift, Assignment, or Time Entry was created yet

  @card:MIG-002 @api @op:Import.stageV4sMigration @negative
  Scenario: Stage V4S migration is refused for more than 3,000 records of one kind
    Given Volunteers for Salesforce is installed with 3,001 Volunteer Hours records and 10 jobs and shifts
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    When "Ada Admin" calls Import.stageV4sMigration
    Then the call is refused with "PW_Error_Too_Many"
    And no Import Batch or Import Row is saved

  @card:MIG-002 @api @op:Import.stageV4sMigration @negative
  Scenario: Stage v4s migration is refused: Volunteers for Salesforce isn't installed in this org
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org does not have Volunteers for Salesforce
    When "Ada Admin" calls Import.stageV4sMigration
    Then the call is refused with "PW_Error_Mig_No_V4s"
    And no Import Batch is saved

  # ---------------------------------------------------------------------------
  # MIG-003: Import volunteers from a spreadsheet (Console wizard "import-wizard")
  # ---------------------------------------------------------------------------

  @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
  Scenario: An admin imports 500 people with a trial first
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a CSV file "500-people.csv" with 500 rows of First Name, Last Name, and Email Address
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" opens the Console at "#/import", uploads "500-people.csv", accepts the guessed column matches, runs the 10-row trial, checks it, and clicks the blue button to import the rest
    Then the wizard shows 10 rows created by the trial and then the progress of the rest
    And after the job finishes 500 new Contacts exist and the Import Batch has Status "Completed"

  @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
  Scenario: Rows with a bad email are listed and skipped
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And a CSV file "mixed.csv" with 20 rows where rows 4 and 9 have the email "not-an-email"
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" imports "mixed.csv" through the wizard at "#/import"
    Then the wizard lists rows 4 and 9 with the column "Email Address" and a plain-words problem
    And 18 Contacts are created and rows 4 and 9 have Status "Problem"

  @card:MIG-003 @api @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
  Scenario: Undo removes only what the batch created
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "people.csv" was imported through the wizard, creating 24 Contacts and updating "Ava Reed"
    And a Contact "Zed Other" created by hand after the import
    When "Ada Admin" clicks Undo this import on the finished step of the wizard and confirms
    Then the 24 created Contacts are gone and "Ava Reed" has her old values back
    And Contact "Zed Other" still exists

  @card:MIG-003 @ui @op:Import.stageFile
  Scenario: The import wizard reaches Import with required answers and the blue button only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" opens the Console at "#/import", answers only the required steps, and clicks only the blue button
    Then the wizard reaches the Import step and Import.stageFile was called

  @card:MIG-003 @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport
  Scenario: Stop saves an import draft and reopening resumes it
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" uploads "people.csv" at "#/import", clicks the red Stop button, and opens the import wizard again
    Then the wizard resumes at the Match columns step with the file still staged
    And Back is a plain link, not a button

  @card:MIG-003 @ui @op:Import.runImport @op:Import.saveMapping @op:Import.stageFile @negative
  Scenario: The import wizard shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And these cases, each tried on its own:
      | operation   | labelKey                     | message                                                   |
      | stageFile   | PW_Error_Mig_Bad_File        | We couldn't read that file. Save it as CSV and try again. |
      | stageFile   | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.   |
      | saveMapping | PW_Error_Not_Found           | We couldn't find that. It may have been removed.          |
      | saveMapping | PW_Error_Mig_No_Email_Column | Match a column to Email so Portwood can find people.      |
      | runImport   | PW_Error_Mig_Trial_First     | Try 10 rows first, then run the rest.                     |
    And Import.the case's operation is set to fail with the case's labelKey
    When "Ada Admin" goes through the import wizard until it calls the case's operation
    Then the step shows the case's message

  @card:MIG-003 @ui @op:Import.runImport @op:Import.runTrial @op:Import.saveMapping @op:Import.stageFile @op:Import.undoImport @a11y
  Scenario: The import wizard works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" opens the Console at "#/import" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # MIG-004: Move from Volunteers for Salesforce (Console wizard "v4s-migration")
  # ---------------------------------------------------------------------------

  @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
  Scenario: An org with V4S sees counts of jobs, shifts, and hours
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" opens the Console at "#/v4s-migration"
    Then the first step shows 4 jobs, 30 shifts, and 120 hours to move

  @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
  Scenario: An org without V4S is told there is nothing to move
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org does not have Volunteers for Salesforce
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" opens the Console at "#/v4s-migration"
    Then the screen says Volunteers for Salesforce is not installed and there is nothing to move
    And there is no Start button

  @card:MIG-004 @api @ui @op:Import.detectV4s @op:Import.stageV4sMigration
  Scenario: The migration stages in batches
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" goes through the wizard at "#/v4s-migration" and clicks the blue Start button on the review step
    Then the screen shows a staged Import Batch with 154 rows, ready to check and import
    And an Import Batch with Source "Volunteers for Salesforce" is saved

  @card:MIG-004 @ui @op:Import.stageV4sMigration
  Scenario: The V4S wizard reaches Start with required answers and the blue button only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And the org has Volunteers for Salesforce objects
    When "Ada Admin" opens the Console at "#/v4s-migration", answers only the required steps, and clicks only the blue button
    Then the wizard reaches Start and Import.stageV4sMigration was called

  @card:MIG-004 @ui @op:Import.detectV4s @op:Import.stageV4sMigration
  Scenario: Stop saves a V4S migration draft and reopening resumes it
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" opens "#/v4s-migration", moves one step forward, clicks the red Stop button, and opens the wizard again
    Then the wizard resumes on the step where "Ada Admin" stopped
    And Back is a plain link, not a button

  @card:MIG-004 @ui @op:Import.stageV4sMigration @negative
  Scenario: The V4S wizard shows "not installed" in plain words on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    And Import.stageV4sMigration is set to fail with "PW_Error_Mig_No_V4s"
    When "Ada Admin" clicks Start in the wizard at "#/v4s-migration"
    Then the step shows "Volunteers for Salesforce isn't installed in this org."

  @card:MIG-004 @ui @op:Import.detectV4s @op:Import.stageV4sMigration @a11y
  Scenario: The V4S wizard works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with these columns and 25 rows:
      """
      First Name,Last Name,Email Address,Mobile,Skills
      """
    When "Ada Admin" opens the Console at "#/v4s-migration" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # MIG-006: batch progress, a staged batch, and the row limit (A26)
  # ---------------------------------------------------------------------------

  @card:MIG-006 @api @op:Import.getImportBatch
  Scenario: See how far an import has got while it runs
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And an Import Batch "Spring Import" with Status "Importing" and 500 rows: 200 Imported, 3 Problem, 1 Skipped, and 296 Pending
    When "Ada Admin" calls Import.getImportBatch with its Id
    Then the answer has status "Importing", rowCount 500, rowsDone 204, created 200, failed 3, and skipped 1
    And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU

  @card:MIG-006 @api @op:Import.openStagedBatch
  Scenario: Open a staged batch in the import wizard
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
    And "Ada Admin" staged the Volunteers for Salesforce move as Import Batch "V4S Move" with Status "Mapped"
    When "Ada Admin" calls Import.openStagedBatch with its Id
    Then the answer is the batch's ImportPreview, with status "Mapped", its row count, and its saved column matches

  @card:MIG-006 @api @op:Import.openStagedBatch @negative
  Scenario: A batch that already ran cannot be opened again
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And an Import Batch "Spring Import" with Status "Completed"
    When "Ada Admin" calls Import.openStagedBatch with its Id
    Then the call is refused with "PW_Error_Mig_Already_Run"

  @card:MIG-006 @api @op:Import.stageFile @negative
  Scenario: A file with more than 5,000 rows is refused with its own message
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "big.csv" with 5,001 rows of First Name, Last Name, and Email Address
    When "Ada Admin" calls Import.stageFile with "big.csv"
    Then the call is refused with "PW_Error_Mig_Too_Many_Rows"
    And no Import Batch was made

  @card:MIG-006 @api @op:Import.stageFile @bulk
  Scenario: A 2 MB file of 5,000 rows stages within budget
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "full.csv" of just under 2 MB with 5,000 rows of First Name, Last Name, Email Address, Mobile, and Skills
    When "Ada Admin" calls Import.stageFile with "full.csv"
    Then the answer has rowCount 5000
    And the call stays within 3 SOQL queries, 3 DML statements, and 9000 ms of CPU

  # ---------------------------------------------------------------------------
  # MIG-007: watch an import run and finish a move (A26)
  # ---------------------------------------------------------------------------

  @card:MIG-007 @api @ui @op:Import.getImportBatch @op:Import.runImport
  Scenario: The import wizard shows the progress of a running import
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "500-people.csv" with 500 rows of First Name, Last Name, and Email Address
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" imports "500-people.csv" at "#/import" with a trial first and clicks Import
    Then the wizard shows rows done of 500, counting up while PW_ImportJob runs
    And when the batch is Completed it shows 500 created and the undo deadline, and stops asking

  @card:MIG-007 @api @ui @op:Import.stageV4sMigration @op:Import.openStagedBatch
  Scenario: A Volunteers for Salesforce move starts with Start and opens in the import wizard
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And the org has Volunteers for Salesforce objects with 4 jobs, 30 shifts, and 120 hours records
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" opens the Console at "#/v4s-migration" and reaches the review step
    Then the blue button says "Start"
    And after Start, Open in the import wizard opens "#/import" on the staged batch at Match columns

  @card:MIG-007 @ui @op:Import.runTrial
  Scenario: The 10-row trial runs while the next step loads
    Given the default Portwood Settings
    And a staff user "Ada Admin" with the "Portwood Admin" permission set group
    And a CSV file "people.csv" with 25 rows of First Name, Last Name, and Email Address
    And "Ada Admin" is signed in to the Console
    When "Ada Admin" reaches Try 10 rows at "#/import" and presses the blue button
    Then the blue button shows it is working and ignores a second press
    And the next step shows the 10 rows the trial made
