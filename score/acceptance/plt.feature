# Acceptance scenarios for platform changes that no contract operation describes (PLT).
# Cards: score/tasks/plt.yaml. Tags and step conventions: score/acceptance/README.md.

@module:plt
Feature: Platform: identity and sharing
  Shared platform code that many cards build on: the identity resolver every portal entry point
  calls, and who among the staff can change which records.

  # ---------------------------------------------------------------------------------------------
  # PLT-001 Kiosk mode identity bound to a kiosk device (PLT-KIOSK)
  # ---------------------------------------------------------------------------------------------

  @card:PLT-001 @api @guest @security
  Scenario: A kiosk session resolves to its Kiosk Device and only the kiosk scope
    Given an active Kiosk Device "Front Desk" at Location "Main Warehouse", paired and unlocked
    And a kiosk session issued for "Front Desk"
    When a portal entry point calls PW_IdentityResolver.resolve with that session
    Then the identity has mode "Kiosk", the kiosk scope only, and the Kiosk Device "Front Desk"
      """
      PW_Kiosk_Device__c by Name
      """
    And the identity names no Contact, so no signed-in volunteer operation accepts it

  @card:PLT-001 @api @guest @security @negative
  Scenario: A kiosk session fails closed when its device is retired or locked again
    Given a kiosk session issued for the Kiosk Device "Front Desk"
    When "Front Desk" is retired, or locked again since the session was issued
    Then PW_IdentityResolver.resolve answers 401 with labelKey "PW_Error_Not_Authorized" before any query of volunteer records
    And a kiosk session for one device never resolves to another device

  @card:PLT-001 @api @guest @bulk
  Scenario: Resolving kiosk sessions for 200 devices stays within budget
    Given 200 active Kiosk Devices, each with a kiosk session
    When each session is resolved in one transaction
    Then the resolver uses one SOQL query for the devices and stays within its CPU budget

  # ---------------------------------------------------------------------------------------------
  # PLT-002 Staff can change program records they do not own
  # ---------------------------------------------------------------------------------------------

  @card:PLT-002 @api @security
  Scenario: A coordinator checks people in on a shift in their chapter that someone else made
    Given chapters "North" and "South" with Chapters on, and coordinators "Kim" and "Lee" who work in "North"
    And "Kim" owns the program "North Pantry" in "North" with a shift today and a Confirmed Assignment for "Ana Ruiz"
    When "Lee" checks Ana in
    Then Ana's Assignment has Status "Checked In"
    And "Kim" still owns "North Pantry"

  @card:PLT-002 @api @security
  Scenario: A coordinator changes a program in their chapter that another coordinator made
    Given coordinators "Kim" and "Lee" who work in chapter "North"
    And "Kim" owns the program "North Pantry" in "North" with the Role "Sorter" and 3 upcoming shifts
    When "Lee" renames "North Pantry" to "North Food Pantry" and sets one shift to 8 People Needed
    Then both changes are saved
    And when "Lee" tries the same on a "South" program owned by someone else, nothing is saved, though "Lee" can still read it

  @card:PLT-002 @api @security
  Scenario: With Chapters off, coordinators change every program
    Given Chapters is off and coordinators "Kim" and "Lee"
    And "Kim" owns the program "Food Rescue" with a shift today and a Confirmed Assignment for "Ana Ruiz"
    When "Lee" checks Ana in and renames "Food Rescue"
    Then both changes are saved
    And an admin can change any program, in any chapter or none

  @card:PLT-002 @api @security
  Scenario: A coordinator links a requirement an admin made
    Given an admin made the Requirement "General waiver"
      """
      PW_Requirement__c (Name, PW_Requirement_Type__c)
      """
    And a coordinator owns the program "Food Rescue" with the Role "Sorter"
    When the coordinator adds "General waiver" to "Sorter"
    Then a Role Requirement links "Sorter" to "General waiver"
    And the coordinator still cannot edit "General waiver" itself

  @card:PLT-002 @api @security @negative
  Scenario: A chapter coordinator still changes only their own chapter's programs
    Given chapters "North" and "South" with Chapters on, and a Chapter Coordinator "Nia" for "North"
    And the programs "North Pantry" in "North" and "South Pantry" in "South", each owned by a coordinator
    When "Nia" lists programs and tries to change "South Pantry" and one of its shifts
    Then "Nia" sees "North Pantry" and not "South Pantry"
    And neither change is saved

  # ---------------------------------------------------------------------------------------------
  # PLT-004 LWC test harness
  # ---------------------------------------------------------------------------------------------

  @card:PLT-004 @api
  Scenario: The LWC tests run with axe checks in one command
    Given the sample component under tools/lwc-harness with a labelled input
    When npm run test:lwc runs
    Then its Jest test passes under sfdx-lwc-jest with the sa11y WCAG 2.1 AA rules
    And when the label is removed the same run fails and names the axe rule and the element

  @card:PLT-004 @api
  Scenario: The local gate and the GitHub static checks run the LWC tests
    When npm run ci:local runs with --fast and with --full, and the GitHub static checks run
    Then each runs npm run test:lwc and fails when it fails
    And with no LWC under force-app yet, each passes and says no LWC tests were found

  # ---------------------------------------------------------------------------------------------
  # PLT-005 Scratch orgs can make portal users (A13)
  # ---------------------------------------------------------------------------------------------

  @card:PLT-005 @api @op:PortalIdentity.createPortalUsers
  Scenario: A fresh scratch org can make a portal user
    Given a scratch org made from config/project-scratch-def.json with Sign-In Mode Large
    And an approved volunteer "Ana Ruiz" with an email
    When an admin calls createPortalUsers for Ana
    Then Ana has an active Experience Cloud user with the standard external profile

  # ---------------------------------------------------------------------------------------------
  # PLT-006 Bundled QR codes for tickets (A12)
  # ---------------------------------------------------------------------------------------------

  @card:PLT-006 @api
  Scenario: A ticket code becomes a QR code with nothing fetched from another site
    Given the built Console and portal bundles
    When a page draws the QR code for ticket code "K7Q2M9XP"
    Then the QR code reads back as "K7Q2M9XP"
    And neither bundle requests the QR library, or anything else for it, from another origin

  # ---------------------------------------------------------------------------------------------
  # PLT-007 Every shift gets a check-in code
  # ---------------------------------------------------------------------------------------------

  @card:PLT-007 @api
  Scenario: Every new shift gets a check-in code
    Given a Program "Food Bank" with a Role "Sorter" and a published weekly schedule
    When the nightly PW_ShiftGenerationJob makes 12 shifts, and a coordinator adds one shift with Check-In Code "SORT-7Q2X"
      """
      Shift = PW_Shift__c (PW_Check_In_Ref__c)
      """
    Then each of the 12 generated shifts has a 12-character Check-In Code, all different, with no 0, O, 1, I, or L
    And the coordinator's shift keeps "SORT-7Q2X"

  # ---------------------------------------------------------------------------------------------
  # PLT-008 Hours, event, engagement, and retention report folders are for staff only
  # ---------------------------------------------------------------------------------------------

  @card:PLT-008 @api
  Scenario: Only staff can open the hours, event, engagement, and retention reports
    Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
    When each looks for the Hours, Event, Engagement, and Retention report and dashboard folders
    Then "Kim Diaz" can open all eight folders and run the reports, but not change the folders
    And "Una Unlisted" sees none of them

  # ---------------------------------------------------------------------------------------------
  # PLT-009 A built-in PDF document provider (A22)
  # ---------------------------------------------------------------------------------------------

  @card:PLT-009 @api @op:Recognition.issueCertificates
  Scenario: Out of the box, a milestone certificate is a PDF
    Given the default Portwood Settings, whose Document Provider is PW_PdfDocumentProvider
    And "Ana Ruiz" earned the milestone "100 Hours"
    When a coordinator issues Ana's certificate
    Then a PDF file is saved for Ana's milestone and its link comes back
      """
      PW_Settings__mdt.Default.PW_Document_Provider__c = PW_PdfDocumentProvider
      """

  @card:PLT-009 @api @op:Recognition.issueCertificates @negative
  Scenario: With Document Provider blank, certificates are refused
    Given Portwood Settings has Document Provider blank
    When a coordinator issues Ana's certificate
    Then the call is refused with "PW_Error_Rec_No_Document_Provider"
    And no file is saved

  # ---------------------------------------------------------------------------------------------
  # PLT-010 Shift check-in codes: no query on insert (A29)
  # ---------------------------------------------------------------------------------------------

  @card:PLT-010 @api
  Scenario: A new shift's check-in code costs no query
    Given a Program "Food Bank" with a Role "Sorter"
    When a coordinator saves 200 shifts at once with no Check-In Code
      """
      Shift = PW_Shift__c (PW_Check_In_Ref__c)
      """
    Then each shift has a 12-character Check-In Code, all different, with no 0, O, 1, I, or L
    And the Shift trigger ran no SOQL query

  @card:PLT-010 @api @negative
  Scenario: A check-in code already in use fails the save, with no retry
    Given a Shift with Check-In Code "SORT7Q2XMN4K"
    When a coordinator saves another shift with Check-In Code "SORT7Q2XMN4K"
    Then the save fails with DUPLICATE_VALUE on the Check-In Code
    And no shift is saved and no other code is drawn

  @card:PLT-011 @api @system @bulk
  Scenario: A transaction that builds 200 portal links reads the portal address once
    Given the Portal Address is "https://volunteer.example.org"
    When one transaction calls PW_PortalAddress.baseUrl 200 times
    Then every call answers "https://volunteer.example.org"
    And the transaction uses at most 2 SOQL queries for it

  @card:PLT-012 @api
  Scenario: The regression runner makes a staff user for each persona
    Given a fresh scratch org with Portwood deployed
    When the regression runner prepares the org
    Then there is one active Standard user for each persona, "Sam Safety", "Casey Coordinator", "Adrian Admin", "Erin Events", "Lee Lead", and "Chris Chapter"
    And each has exactly its own Portwood permission set group
    And a second run makes no new users

  @card:PLT-012 @api
  Scenario: A regression script acts as a named persona
    Given the persona users exist
    When a script asks for "Casey Coordinator"
    Then its requests run as that user, and a call only an admin may make is refused with "PW_Error_Not_Authorized"
    And no username, session, or code appears in the report or the console

  @card:PLT-012 @api @guest
  Scenario: A regression script gets a portal session from a magic link
    Given a volunteer "Ava Reed" with an email address
    When a script asks for a portal session for "Ava Reed"
    Then it signs in through the magic link, reading the code from the test Messaging double, never from email
    And portwood/v1 calls made with that session act for "Ava Reed" only

  @card:PLT-013 @api @negative
  Scenario: A local named like a class constant fails the scan
    Given a class with the constant MAX_ROWS and a method with a local named max_rows
    When the Code Analyzer scan runs with Portwood's custom rules
    Then the scan fails, naming the class, the line, and the rule
    And the same local in a class without that constant passes

  @card:PLT-015 @api @security
  Scenario: A shift lead cannot read another lead's Placement
    Given Chapters is off
    And "Leo Lead" and "Lee Lead" hold Portwood Shift Lead and are members of the PW_All_Staff group
    And a Placement for "Ana Ruiz" with "Lee Lead" as Staff Supervisor, shared Read/Edit with PW_All_Staff for the reason All Staff
    When Leo queries Placements in user mode, and opens Ana's Placement by its Id
    Then Leo finds no Placement, and the record tells him he does not have access
    And "Casey Coordinator" can still open and edit Ana's Placement

  @card:PLT-015 @api @security
  Scenario: Event staff cannot read or edit another event's Team Day Request
    Given Chapters is on, and "Evan Events" holds Portwood Event Staff and is on the North chapter's staff
    And a Team Day Request from "Acme Builders" for the "Spring Fun Run" event that other staff run, in the North chapter, shared Read/Edit with the North chapter's group and with PW_All_Staff
    When Evan queries Team Day Requests in user mode, and saves a new Headcount on Acme's request
    Then Evan finds no request, and the save is refused for lack of access
    And "Casey Coordinator" can still open and edit Acme's request

  @card:PLT-017 @api
  Scenario: A fresh build compiles while some operations are not built yet
    Given m1/integration with SET-011, SET-012, TRN-007, and ASG-014 merged
    When the maintainer runs npm run contracts:gaps and deploys force-app/core to a fresh scratch org
    Then no live service lacks an operation its contract declares, and the deploy compiles
    And Hours.sumHours answers "PW_Error_Not_Implemented" until HRS-014 builds it

  @card:PLT-018 @ui
  Scenario: A persona opens a Console page with no password prompt
    Given the persona users exist in a scratch org
    When a script opens the Console as "Casey Coordinator"
    Then the Console's first page shows, not Change Your Password
    And no password, session, or frontdoor link appears in the report, the console, or any file

  @card:PLT-018 @api @guest
  Scenario: A full regression run signs in more than 30 times in 15 minutes
    Given a scratch org
    When scripts ask for 40 portal sessions within 15 minutes from one runner
    Then every session is made, the helper clearing the rate-limit buckets when a sign-in answers "PW_Error_Rate_Limited"
    And no Apex setting, flag, or allow list changes the limit

  @card:PLT-018 @api @negative @security
  Scenario: The limit reset refuses an org that is not a scratch org
    Given an org alias that points at a sandbox or a production org
    When the regression helper is asked to clear the rate-limit buckets there
    Then it refuses before any query or delete, and says the org is not a scratch org

  @card:PLT-018 @api
  Scenario: Apex tests in a fresh scratch org run with Portwood admin access
    Given a fresh scratch org with every package deployed and no permission set assigned to its own user
    When ci:local or the regression runner starts the Apex tests there
    Then the org's own user holds PW_Admin and PW_Demographics before the first test runs
    And a test that reads in user mode as that user is not refused for lack of Portwood access

  @card:PLT-019 @api @security
  Scenario: A coordinator sees the names only of people they can open
    Given a coordinator "Casey Coordinator" who can read Payouts but not the Contact "Hidden Person"
    And a Payout for "Hidden Person" and one for "Ana Ruiz", whom Casey can read
    When an operation that lists those Payouts answers Casey through PW_ReadableRecords
    Then Ana's row has her name and Hidden Person's row has a blank name
    And both rows come back

  @card:PLT-020 @api @negative
  Scenario: The job catalog's tests pass whatever Portwood jobs the org already runs
    Given "Portwood: PW_ChapterSharingJob" and "Portwood: PW_IdentityCleanupJob" are scheduled in the org
    When PW_JobCatalogTest runs
    Then every test in it passes
    And both jobs are still scheduled, with the same CronTrigger Ids and next run times

  @card:PLT-021 @api
  Scenario: A deploy goes through while Portwood jobs are scheduled
    Given "Portwood: PW_IdentityCleanupJob" and "Portwood: PW_HoursRollupJob" are scheduled through the job catalog
    And PW_HoursRollupJob is not converted yet, so it is still Schedulable
    When PW_IdentityCleanupJob, PW_HoursRollupJob, PW_HoursServices, PW_IdentitySystem, and PW_JobCatalog are deployed again
    Then the deploy succeeds
    And both jobs are still scheduled with the same CronTrigger Ids, and each CronTrigger runs PW_ScheduledWork

  @card:PLT-021 @api @negative
  Scenario: A scheduled job whose class is gone stops itself
    Given PW_ScheduledWork is scheduled as "Portwood: PW_NoSuchJob" for the class "PW_NoSuchJob"
    When it runs
    Then its CronTrigger is gone
    And the failure names PW_NoSuchJob, and every other scheduled job is still there

  @card:PLT-022 @api @negative
  Scenario: A scheduled class that names other Portwood code fails the scan
    Given a new class PW_NightlyThingJob that implements Schedulable
    And a PW_ScheduledWork that names PW_ErrorLog
    When the Code Analyzer scan runs with Portwood's custom checks
    Then the scan fails, naming both classes and docs/build/job-catalog.md
    And with PW_NightlyThingJob implementing PW_ScheduledJob and PW_ScheduledWork naming only PW_ScheduledJob, the scan passes

  @card:PLT-022 @api @negative @security
  Scenario: A readability check through UserRecordAccess fails the scan
    Given a selector that keeps the Ids whose UserRecordAccess.HasReadAccess is true
    When the Code Analyzer scan runs with Portwood's custom checks
    Then the scan fails, naming the class and SECURITY.md
    And a selector that checks the same Ids with a user-mode query of the records passes
