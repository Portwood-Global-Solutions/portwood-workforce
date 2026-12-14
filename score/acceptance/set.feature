@module:set
Feature: Setup
  Gets an org ready to use Portwood: the Set up Portwood wizard, Portwood Settings and the switches
  that turn each part on or off, checks that a Salesforce click worked, permission set groups for
  staff, sample data, the sign-up snippet for the org's own website, portal branding, and the
  drafts that Stop saves in every wizard. Only a Portwood admin may change setup.

  # ---------------------------------------------------------------------------------------------
  # SET-001 Setup service: wizard
  # ---------------------------------------------------------------------------------------------

  @card:SET-001 @api @op:Setup.getSetupStatus
  Scenario: Where Set up Portwood stands
    Given an admin
      """
      User with the PW_Admin permission set group
      """
    And Portwood Settings has Organization Name "Riverside Food Bank" and Sign-In Mode "Small"
      """
      PW_Settings__mdt.Default.PW_Org_Display_Name__c = Riverside Food Bank
      PW_Settings__mdt.Default.PW_Identity_Mode__c = Small
      """
    And the org has one Active program "Food Rescue" and one Active waiver template "Adult Waiver"
    And the portal site is not there yet, because Digital Experiences is not turned on
    When the admin opens Set up Portwood
    Then the answer is a SetupStatus with identityMode "Small"
    And it has one step for each of Organization, SignIn, Features, Sender, FirstProgram, FirstWaiver, Portal, Permissions, SampleData, and Documents
    And the Organization, FirstProgram, and FirstWaiver steps are done
    And the Portal step is not done and carries a setupUrl that opens the Digital Experiences page in Salesforce Setup
    And every step carries a labelKey for its plain-language title
    And percentComplete is the share of done steps, rounded down
    And portalUrl is empty, because there is no portal site yet

  @card:SET-001 @api @op:Setup.getSetupStatus @negative @security
  Scenario: Get setup status is refused: Only a Portwood admin can change setup
    Given a coordinator
      """
      User with the PW_Coordinator permission set group and not PW_Admin
      """
    When the coordinator opens Set up Portwood
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And no setup step is in the answer

  @card:SET-001 @api @op:Setup.getSetupStatus @negative @security
  Scenario: Setup status shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
    When that user opens Set up Portwood
    Then the call is refused
    And no record is read or changed

  @card:SET-001 @api @op:Setup.saveOrgProfile
  Scenario: Save the organization, logo, sign-in mode, sender, and time zone
    Given an admin
    And a verified org-wide email address "volunteer@example.org"
      """
      OrgWideEmailAddress (Address = volunteer@example.org, verified)
      """
    When the admin saves the organization profile:
      """
      {
        "input": {
          "organizationName": "Riverside Food Bank",
          "logo": { "fileName": "logo.png", "fileBase64": "<a small PNG>" },
          "identityMode": "Small",
          "senderAddressId": "{volunteer@example.org}",
          "timeZone": "America/Chicago"
        }
      }
      """
    Then a file "logo.png" is saved for the portal logo
      """
      ContentVersion (Title = logo, PathOnClient = logo.png)
      """
    And the file is shared with the portal site, so a guest on the portal sees the logo
    And the answer has a deploymentId and pending true
    And the background deployment sets Organization Name "Riverside Food Bank", Sign-In Mode "Small", and Default Time Zone "America/Chicago" on Portwood Settings
      """
      PW_Settings__mdt.Default: PW_Org_Display_Name__c, PW_Identity_Mode__c, PW_Default_Time_Zone__c
      """
    And emails Portwood sends come from "volunteer@example.org"
      """
      PW_Settings__mdt.Default.PW_Sender_Email__c = volunteer@example.org; PW_Logo_File__c = the new ContentVersion Id
      """

  @card:SET-001 @api @op:Setup.saveOrgProfile @negative
  Scenario: Save the organization is refused when the name is blank
    Given an admin
    When the admin saves the organization profile with an empty organization name and time zone "America/Chicago"
    Then the call is refused with "PW_Error_Validation"
    And no file is saved and no deployment starts

  @card:SET-001 @api @op:Setup.saveOrgProfile @negative
  Scenario: Save the organization is refused for a time zone that does not exist
    Given an admin
    When the admin saves the organization profile with name "Riverside Food Bank" and time zone "Mars/Olympus"
    Then the call is refused with "PW_Error_Validation"
    And no deployment starts

  @card:SET-001 @api @op:Setup.saveOrgProfile @negative @security
  Scenario: Save the organization is refused for a coordinator
    Given a coordinator
    When the coordinator saves the organization profile with name "Riverside Food Bank" and time zone "America/Chicago"
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And no file is saved and no deployment starts

  @card:SET-001 @api @op:Setup.verifySetupStep
  Scenario: Check that a Salesforce click (for example turning on Digital Experiences) worked
    Given an admin
    And Digital Experiences is turned on and the portal site "PW_Volunteer_Portal" exists
      """
      Network (Name = PW_Volunteer_Portal, UrlPathPrefix = volunteer)
      """
    When the admin checks the Portal step
    Then the answer is a SetupCheckResult for stepKey "Portal" with passed true
    And its messageKey names a label that says the step worked

  @card:SET-001 @api @op:Setup.verifySetupStep
  Scenario: A step check that did not pass says what to fix
    Given an admin
    And the portal site "PW_Volunteer_Portal" does not exist
    When the admin checks the Portal step
    Then the answer is a SetupCheckResult for stepKey "Portal" with passed false
    And its messageKey names a label that tells the admin to turn on Digital Experiences
    And nothing is changed

  @card:SET-001 @api @op:Setup.verifySetupStep @negative
  Scenario: Check a setup step is refused for a step that does not exist
    Given an admin
    When the admin checks a step named "Bogus"
    Then the call is refused with "PW_Error_Validation"

  @card:SET-011 @api @op:Setup.listStaffUsers
  Scenario: List the staff users an admin can give Portwood groups to
    Given an admin
    And active staff users "Dev Shah" with no Portwood group and "Cara Diaz" with the "PW_Coordinator" group
    And an inactive staff user "Ina Old", a portal user "Pat Gray", and the site guest user
    When the admin calls Setup.listStaffUsers
    Then the answer lists "Cara Diaz" with groups ["PW_Coordinator"] and then "Dev Shah" with no groups, each with userId, name, and email
      """
      StaffUserView = { userId, name, email, groups: List<PortwoodGroup> }
      """
    And it lists the admin too, and never "Ina Old", "Pat Gray", or the guest user

  @card:SET-011 @api @op:Setup.listStaffUsers @negative
  Scenario: A coordinator cannot list staff users
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Setup.listStaffUsers
    Then the call is refused with "PW_Error_Set_Not_Admin"

  @card:SET-011 @api @op:Setup.listStaffUsers @bulk
  Scenario: List staff users stops at 200
    Given an admin and 250 active staff users
    When the admin calls Setup.listStaffUsers
    Then the answer has 200 StaffUserViews, the first 200 by name
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:SET-001 @api @op:Setup.assignPermissions
  Scenario: Give users Portwood permission set groups
    Given an admin
    And staff users "Cara Diaz" and "Dev Shah" with no Portwood permission set group
    When the admin gives Cara the "PW_Coordinator" group and Dev the "PW_Shift_Lead" group
      """
      { "assignments": [
          { "userId": "{Cara Diaz}", "groupName": "PW_Coordinator" },
          { "userId": "{Dev Shah}", "groupName": "PW_Shift_Lead" } ] }
      """
    Then Cara has a PermissionSetAssignment for the "PW_Coordinator" permission set group (label "Portwood Coordinator")
    And Dev has a PermissionSetAssignment for the "PW_Shift_Lead" permission set group
    And the answer has 2 RecordResults with success true

  @card:SET-001 @api @op:Setup.assignPermissions @negative
  Scenario: One user who cannot be found does not stop the other assignments
    Given an admin
    And a staff user "Cara Diaz" and an inactive user "Dev Shah"
    When the admin gives Cara and Dev the "PW_Coordinator" group in one call
    Then Cara has a PermissionSetAssignment for the "PW_Coordinator" permission set group
    And the answer has 2 RecordResults: Cara's with success true, and Dev's with success false and errorKey "PW_Error_Not_Found"
    And Dev has no new PermissionSetAssignment

  @card:SET-001 @api @op:Setup.assignPermissions @negative
  Scenario: A group outside the Portwood groups is refused
    Given an admin
    And a staff user "Cara Diaz"
    When the admin gives Cara a group named "System_Admin_Everything"
    Then the call is refused with status 400, because groupName must be one of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, PW_Chapter_Coordinator, or PW_Safety_Officer
    And Cara has no new PermissionSetAssignment

  @card:SET-001 @api @op:Setup.assignPermissions @negative
  Scenario: Give permission set groups is refused for more than 200 people
    Given an admin
    And 201 staff users
    When the admin gives all 201 users the "PW_Coordinator" group in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no PermissionSetAssignment is created

  @card:SET-001 @api @op:Setup.assignPermissions @negative @security
  Scenario: A coordinator cannot give out permission set groups
    Given a coordinator
    And a staff user "Dev Shah"
    When the coordinator gives Dev the "PW_Admin" group
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And Dev has no new PermissionSetAssignment

  @card:SET-001 @api @op:Setup.assignPermissions @bulk
  Scenario: Give 200 people a permission set group in one call
    Given an admin
    And 200 staff users with no Portwood permission set group
    When the admin gives all 200 users the "PW_Coordinator" group in one call
    Then each of the 200 users has a PermissionSetAssignment for the "PW_Coordinator" group
    And the answer has 200 RecordResults with success true
    And the call stays within 3 SOQL queries, 1 DML statement, and 800 ms of CPU

  @card:SET-001 @api @op:Setup.loadSampleData @negative @security
  Scenario: Load sample data is refused for a coordinator
    Given a coordinator
    When the coordinator loads the "Small" sample data
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And no Program is created

  # ---------------------------------------------------------------------------------------------
  # SET-002 Setup service: settings
  # ---------------------------------------------------------------------------------------------

  @card:SET-002 @api @op:Setup.getSettings
  Scenario: Portwood Settings and feature switches
    Given an admin
    And Portwood Settings has these values:
      | Setting              | Value       |
      | Sign-In Mode         | Small       |
      | Who Approves Hours   | Coordinator |
      | Waitlists On         | true        |
      | Small Group Size     | 5           |
      | Value of an Hour     | 33.49       |
      | Events On            | false       |
      | Training On          | true        |
    And those settings are these fields
      """
      PW_Settings__mdt.Default: PW_Identity_Mode__c, PW_Hours_Approval_Mode__c, PW_Waitlist_Enabled__c,
      PW_Small_Group_Threshold__c, PW_Volunteer_Hour_Value__c, PW_Events_Enabled__c, PW_Training_Enabled__c
      """
    When the admin opens Portwood Settings
    Then the answer is a SettingsView with identityMode "Small", hoursApprovalMode "Coordinator", waitlistEnabled true, smallGroupThreshold 5, and volunteerHourValue 33.49
    And its features list Events as off and Training as on
    And its values carry every setting by setting key, such as firstReminderHours "48" and secondReminderHours "3"

  @card:SET-002 @api @op:Setup.getSettings @negative @security
  Scenario: Portwood Settings shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
    When that user opens Portwood Settings
    Then the call is refused
    And no setting is in the answer

  @card:SET-002 @api @op:Setup.saveSettings
  Scenario: Change settings (deployed in the background, since they are custom metadata)
    Given an admin
    And Portwood Settings has Who Approves Hours "Automatic" and Small Group Size 5
    When the admin saves these changes:
      """
      { "changes": [
          { "settingKey": "hoursApprovalMode", "value": "Coordinator" },
          { "settingKey": "smallGroupThreshold", "value": "10" } ] }
      """
    Then the answer has a deploymentId and pending true
    And when the background deployment finishes, Portwood Settings has Who Approves Hours "Coordinator" and Small Group Size 10
      """
      PW_Settings__mdt.Default.PW_Hours_Approval_Mode__c = Coordinator
      PW_Settings__mdt.Default.PW_Small_Group_Threshold__c = 10
      """
    And the call stays within 1 SOQL query, 0 DML statements, and 1500 ms of CPU

  @card:SET-002 @api @op:Setup.saveSettings @negative
  Scenario: Save settings is refused: We don't know that setting
    Given an admin
    When the admin saves a change to a setting named "favoriteColor" with value "blue"
    Then the call is refused with "PW_Error_Set_Unknown_Setting"
    And no deployment starts

  @card:SET-002 @api @op:Setup.saveSettings @negative
  Scenario: Save settings is refused: That value doesn't fit this setting
    Given an admin
    When the admin saves a change to "smallGroupThreshold" with value "lots"
    Then the call is refused with "PW_Error_Set_Bad_Value"
    And no deployment starts
    And Portwood Settings still has its old Small Group Size

  @card:SET-002 @api @op:Setup.saveSettings @negative
  Scenario: One bad value stops the whole settings change
    Given an admin
    When the admin saves "hoursApprovalMode" as "Coordinator" and "volunteerHourValue" as "-5" in one call
    Then the call is refused with "PW_Error_Set_Bad_Value"
    And no deployment starts, so Who Approves Hours is unchanged too

  @card:SET-002 @api @op:Setup.saveSettings @negative @security
  Scenario: Save settings is refused for a coordinator
    Given a coordinator
    When the coordinator saves "waitlistEnabled" as "false"
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And no deployment starts

  @card:SET-002 @api @op:Setup.saveSettings @bulk
  Scenario: Save 50 setting changes in one call
    Given an admin
    And 50 changes, each to a different setting key with a value that fits it
    When the admin saves all 50 changes in one call
    Then the answer has one deploymentId and pending true
    And the one background deployment carries all 50 changes
    And the call stays within 1 SOQL query, 0 DML statements, and 1500 ms of CPU

  @card:SET-002 @api @op:Setup.setFeatures
  Scenario: Switch parts of Portwood on or off; menus show only what is on
    Given an admin
    And Portwood Settings has Events On false and Training On true
    When the admin switches Events on and Training off
      """
      { "toggles": [ { "featureKey": "events", "enabled": true }, { "featureKey": "training", "enabled": false } ] }
      """
    Then the answer has a deploymentId and pending true
    And when the background deployment finishes, Portwood Settings has Events On true and Training On false
      """
      PW_Settings__mdt.Default.PW_Events_Enabled__c = true
      PW_Settings__mdt.Default.PW_Training_Enabled__c = false
      """
    And getSettings then lists Events as on and Training as off, so the Console menu shows Events and hides Training

  @card:SET-002 @api @op:Setup.setFeatures @negative
  Scenario: Switch features is refused for a part of Portwood that does not exist
    Given an admin
    When the admin switches on a feature named "teleporter"
    Then the call is refused with "PW_Error_Set_Unknown_Setting"
    And no deployment starts

  @card:SET-002 @api @op:Setup.setFeatures @negative @security
  Scenario: Switch features is refused for a coordinator
    Given a coordinator
    When the coordinator switches Events on
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And no deployment starts

  @card:SET-002 @api @op:Setup.setFeatures @bulk
  Scenario: Switch every part of Portwood in one call
    Given an admin
    And 18 toggles: each of the 9 feature keys switched off and then on
      """
      chapters, events, screening, training, stipends, kiosk, leaderboard, waitlist, autoFill
      """
    When the admin sends all 18 toggles in one call
    Then the answer has one deploymentId and pending true
    And when the background deployment finishes, every feature is on, because the last toggle for each feature wins
    And the call stays within 1 SOQL query, 0 DML statements, and 1000 ms of CPU

  @card:SET-002 @api @op:Setup.buildEmbedSnippet
  Scenario: Write the website sign-up snippet the admin pastes into their own site
    Given an admin
    And the portal site "PW_Volunteer_Portal" exists with URL prefix "volunteer"
    When the admin asks for the "Frame" snippet
    Then the answer is an HTML snippet with one frame whose address is the portal site's open-shifts page
    And the snippet names no host other than the org's own portal site
    And the snippet loads no script, font, or style from anywhere else
    And the call stays within 3 SOQL queries and 0 DML statements

  @card:SET-002 @api @op:Setup.buildEmbedSnippet @negative
  Scenario: Write the embed snippet is refused before the portal site exists
    Given an admin
    And the portal site "PW_Volunteer_Portal" does not exist
    When the admin asks for the "Frame" snippet
    Then the call is refused with "PW_Error_Set_Site_Missing"

  @card:SET-012 @api @op:Setup.getSettingsSaveStatus
  Scenario: A settings save says when it is saved or why it failed
    Given an admin who saved a setting change and got a deploymentId
    When the admin asks for the save's status
    Then the answer has state "Saving" while no Portwood Error Log entry has that deploymentId as its Context ID
    And it has state "Saved" once the deployment's callback writes an INFO entry for it
    And it has state "Failed" with messageKey "PW_Error_Set_Save_Failed" once the callback writes an ERROR entry for it
    And the call stays within 1 SOQL query and 0 DML statements

  @card:SET-002 @api @op:Setup.saveSettings @negative
  Scenario: Save settings is refused when the org does not let Apex deploy
    Given an admin
    And the org refuses metadata deployments from Apex
    When the admin saves Who Approves Hours "Coordinator"
    Then the call is refused with "PW_Error_Set_Save_Failed"
    And Portwood Settings keeps its old Who Approves Hours

  @card:SET-002 @api @op:Setup.getPortalBranding @public
  Scenario: The portal's logo, colors, and name
    Given Portwood Settings has Organization Name "Riverside Food Bank" and Brand Color "#1B5E8C"
      """
      PW_Settings__mdt.Default.PW_Org_Display_Name__c = Riverside Food Bank
      PW_Settings__mdt.Default.PW_Brand_Color__c = #1B5E8C
      """
    And the admin saved a portal logo
    And nobody is signed in to the portal
    When a visitor's browser asks for the portal branding with no session
      """
      POST /services/apexrest/portwood/v1/setup/getPortalBranding  {}
      """
    Then the answer has organizationName "Riverside Food Bank", primaryColor "#1B5E8C", an accentColor, a logoUrl, and giveEnabled
    And the answer holds only those five fields: no Help Email, no settings, no record Ids, and no user names

  @card:SET-002 @api @op:Setup.getPortalBranding @public @security
  Scenario: Portal branding with no logo still answers safely
    Given Portwood Settings has Organization Name "Riverside Food Bank" and no portal logo
    When a visitor's browser asks for the portal branding with no session
    Then the answer has organizationName "Riverside Food Bank" and no logoUrl
    And the call stays within 2 SOQL queries, 0 DML statements, and 200 ms of CPU

  @card:SET-002 @api @op:Setup.getPortalBranding @public @security
  Scenario: The logo loads through the real portal site
    Given an admin saved a PNG logo in Set up Portwood
    When a signed-out person asks for the portal's branding through the real portal site (the site's address and its API path)
    Then the answer has a logoUrl
    And that address answers HTTP 200 with an image through the real site

  # ---------------------------------------------------------------------------------------------
  # SET-003 Setup service: drafts
  # ---------------------------------------------------------------------------------------------

  @card:SET-003 @api @op:Setup.saveWizardDraft
  Scenario: Save a wizard's place when someone presses Stop
    Given an admin
    When the admin presses Stop on step "Sender" of Set up Portwood:
      """
      { "input": {
          "wizardKey": "setup-wizard",
          "title": "Finish setting up Portwood",
          "stepKey": "Sender",
          "payloadJson": "{\"organizationName\":\"Riverside Food Bank\",\"identityMode\":\"Small\"}" } }
      """
    Then a Wizard Draft exists with Wizard "setup-wizard", Title "Finish setting up Portwood", and the answers saved
      """
      PW_Wizard_Draft__c (PW_Wizard_Name__c, PW_Title__c, PW_Step__c = Sender, PW_State_Json__c), owned by the admin
      """
    And the answer is a WizardDraftView with a draftId, stepKey "Sender", the same payloadJson, an updatedAt of now, and ownerName the admin's name

  @card:SET-003 @api @op:Setup.saveWizardDraft
  Scenario: Pressing Stop again updates the same draft
    Given an admin with a Wizard Draft for "setup-wizard" stopped on step "Sender"
    When the admin presses Stop on step "Portal" of the same draft
    Then there is still exactly one Wizard Draft for "setup-wizard"
    And it is on step "Portal" with the new answers

  @card:SET-003 @api @op:Setup.saveWizardDraft @negative
  Scenario: Save wizard draft is refused when the wizard name is blank
    Given an admin
    When the admin saves a draft with an empty wizardKey and title "Finish setting up Portwood"
    Then the call is refused with "PW_Error_Validation"
    And no Wizard Draft is saved

  @card:SET-003 @api @op:Setup.saveWizardDraft @negative
  Scenario: Save wizard draft is refused: Someone finished or deleted this draft
    Given an admin with a Wizard Draft for "setup-wizard"
    And another admin threw that draft away
    When the first admin presses Stop on that draft again
    Then the call is refused with "PW_Error_Set_Draft_Gone"
    And no new Wizard Draft is made in its place

  @card:SET-003 @api @op:Setup.saveWizardDraft @negative @security
  Scenario: Save wizard draft changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
    When that user saves a draft for "setup-wizard"
    Then the call is refused
    And no Wizard Draft is saved

  @card:SET-003 @api @op:Setup.saveWizardDraft @bulk
  Scenario: Saving a draft stays inside its budget with 200 drafts in the org
    Given an admin
    And 200 Wizard Drafts already in the org
    When the admin presses Stop on step "Sender" of a new Set up Portwood draft
    Then one more Wizard Draft is saved
    And the call stays within 1 SOQL query, 1 DML statement, and 300 ms of CPU

  @card:SET-003 @api @op:Setup.listWizardDrafts
  Scenario: Unfinished wizards, for Home
    Given an admin
    And these Wizard Drafts:
      | Wizard        | Title                             | Step   | Saved         |
      | setup-wizard  | Finish setting up Portwood        | Sender | 2 days ago    |
      | program-wizard| Finish setting up Spring Food Drive | Roles | 1 hour ago    |
    When the admin opens Home
    Then the answer has 2 WizardDraftViews, newest first: "Finish setting up Spring Food Drive", then "Finish setting up Portwood"
    And each carries its wizardKey, stepKey, payloadJson, updatedAt, and ownerName

  @card:SET-003 @api @op:Setup.discardWizardDraft
  Scenario: Throw away an unfinished wizard
    Given an admin
    And Wizard Drafts "Finish setting up Portwood" and "Finish setting up Spring Food Drive"
    When the admin throws away "Finish setting up Portwood"
    Then that Wizard Draft is deleted
    And the answer lists only "Finish setting up Spring Food Drive"

  @card:SET-003 @api @op:Setup.discardWizardDraft @negative
  Scenario: Throwing away a draft someone already threw away is refused
    Given an admin with a Wizard Draft that another admin already threw away
    When the admin throws that draft away
    Then the call is refused with "PW_Error_Set_Draft_Gone"

  # ---------------------------------------------------------------------------------------------
  # SET-004 Set up Portwood (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:SET-004 @api @ui @op:Setup.getSetupStatus @op:Setup.saveOrgProfile @op:Setup.assignPermissions @op:Setup.verifySetupStep
  Scenario: An admin finishes setup with only the required answers
    Given an admin has the Console open on Set up Portwood
      """
      {{org}}/lightning/n/PW_Console#/setup
      """
    And staff users "Cara Diaz" and "Dev Shah"
    When the admin types "Riverside Food Bank", keeps the suggested time zone, keeps Magic link for sign-in, picks Cara as a coordinator and Dev as a shift lead, and presses only the blue button through to Finish
    Then the review step read back the organization, the sign-in mode, and the two people before Finish
    And Portwood Settings gets Organization Name "Riverside Food Bank" and Sign-In Mode "Small"
    And Cara has the "PW_Coordinator" group and Dev has the "PW_Shift_Lead" group
    And the wizard shows what to do next as blue buttons
    And no Wizard Draft is left for Set up Portwood

  @card:SET-004 @api @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
  Scenario: Stop saves a draft and the wizard opens where it stopped
    Given an admin has the Console open on Set up Portwood
    And the admin typed "Riverside Food Bank" and moved on to the Sign-in step
    When the admin presses the red Stop button
    Then a Wizard Draft for "setup-wizard" is saved on the Sign-in step with "Riverside Food Bank" in its answers
    And Home lists "Finish setting up Portwood"
    And opening it from Home reopens the wizard on the Sign-in step with "Riverside Food Bank" filled in
    And Back on that step is a plain link to the Your organization step

  @card:SET-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
  Scenario: An admin adds a first program and a first waiver in Set up Portwood
    Given an admin has the Console open on Set up Portwood at the First program step
    When the admin names the program "Food Rescue" with one role "Food Sort", goes on, types the waiver text for "General Waiver", picks "Food Rescue", and presses only the blue button through to Finish
    Then a Program "Food Rescue" with Status "Active" and a Role "Food Sort" exist
    And an Active Waiver Template "General Waiver" is required for "Food Sort"
    And Where Set up Portwood stands shows the FirstProgram and FirstWaiver steps as done

  @card:SET-004 @api @ui @op:Setup.listStaffUsers @op:Setup.assignPermissions
  Scenario: The Your team step lists the active staff to choose from
    Given an admin has the Console open on Set up Portwood at the Your team step
    And active staff users "Cara Diaz" with the "PW_Coordinator" group and "Dev Shah" with none
    When the step opens
    Then it lists "Cara Diaz" (shown as a coordinator already) and "Dev Shah", by name, from Setup.listStaffUsers
    And choosing "Dev Shah" as a shift lead and pressing the blue button gives Dev the "PW_Shift_Lead" group

  @card:SET-004 @api @ui @op:Setup.verifySetupStep
  Scenario: A failed step check says what to fix
    Given an admin has the Console open on Set up Portwood at the Portal step
    And the portal site "PW_Volunteer_Portal" does not exist
    When the admin clicks Check it worked
    Then the step says in plain words that Digital Experiences is not turned on yet
    And it offers the link that opens that Setup page in a new tab
    And the Portal step is still not done

  @card:SET-004 @api @ui @op:Setup.saveOrgProfile @negative
  Scenario: A blank organization name is caught on the step
    Given an admin has the Console open on Set up Portwood
    When the admin leaves the organization name empty and presses the blue button
    Then the step shows the message for "PW_Error_Validation" next to the name
    And the wizard stays on the Your organization step

  @card:SET-004 @api @ui @op:Setup.getSetupStatus @negative @security
  Scenario: A coordinator opening Set up Portwood is told only an admin can
    Given a coordinator has the Console open on Set up Portwood
    When the screen loads
    Then the screen shows the message for "PW_Error_Set_Not_Admin"
    And no setup step can be changed

  @card:SET-004 @api @ui @op:Setup.discardWizardDraft @negative
  Scenario: Resuming a draft someone threw away says so
    Given an admin has Home open with the draft "Finish setting up Portwood"
    And another admin throws that draft away
    When the first admin opens the draft and presses Stop again
    Then the step shows the message for "PW_Error_Set_Draft_Gone"

  @card:SET-004 @ui @op:Setup.assignPermissions @bulk
  Scenario: Picking staff from 200 users stays usable
    Given an admin has the Console open on Set up Portwood at the Your team step
    And 200 staff users
    When the admin opens the people picker
    Then the list shows users a page at a time, sorted by name
    And the admin can reach every page and pick any user with the keyboard alone

  @card:SET-004 @ui @a11y
  Scenario: Set up Portwood works with the keyboard alone
    Given an admin has the Console open on Set up Portwood
    When the admin goes through every step using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And every button has words and an icon
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # SET-005 Change Portwood settings (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:SET-005 @api @ui @op:Setup.getSettings @op:Setup.setFeatures
  Scenario: An admin turns Events on and the Events menu appears
    Given Portwood Settings has Events On false
    And an admin has the Console open on Settings
      """
      {{org}}/lightning/n/PW_Console#/settings
      """
    And the Console menu has no Events item
    When the admin turns on Events on the Features step and saves on the review step
    Then the review step read back "Events: on" before Save
    And when the background deployment finishes, Portwood Settings has Events On true
    And after a reload the Console menu shows Events

  @card:SET-005 @api @ui @op:Setup.buildEmbedSnippet
  Scenario: An admin copies the embed snippet for their website
    Given the portal site "PW_Volunteer_Portal" exists
    And an admin has the Console open on Settings
    When the admin opens Website sign-up, picks the frame snippet, and clicks Copy
    Then the clipboard holds the snippet from buildEmbedSnippet
    And the screen says the snippet was copied
    And the screen tells the admin to allow their website's address in the site's clickjack settings

  @card:SET-005 @api @ui @op:Setup.getSettings @op:Setup.saveSettings @op:Setup.getSettingsSaveStatus
  Scenario: A setting change is saved and shown on the review step
    Given Portwood Settings has Who Approves Hours "Automatic"
    And an admin has the Console open on Settings
    When the admin picks Coordinator on the Hours step, presses the blue button to the review step, and clicks Save
    Then the review step read back "Coordinator approves hours" before Save
    And saveSettings is called with hoursApprovalMode "Coordinator"
    And when the background deployment finishes, Portwood Settings has Who Approves Hours "Coordinator"
    And the screen says the change is saving, asks getSettingsSaveStatus every few seconds, and says it is saved when the answer is Saved

  @card:SET-005 @api @ui @op:Setup.saveSettings
  Scenario: Settings reaches Save with only the blue button
    Given an admin has the Console open on Settings
    When the admin presses only the blue button on every step, changing nothing
    Then the wizard reaches the review step and Save
    And Save calls saveSettings
    And Back on every step is a plain link

  @card:SET-005 @api @ui @op:Setup.saveWizardDraft
  Scenario: Stop keeps unsaved settings as a draft
    Given an admin has the Console open on Settings
    And the admin changed Small Group Size to 10 and moved on to the next step
    When the admin presses the red Stop button
    Then a Wizard Draft for the settings wizard is saved through Setup.saveWizardDraft with Small Group Size 10 in its answers
    And no settings deployment starts
    And opening it from Home reopens Settings on the same step with 10 filled in

  @card:SET-005 @api @ui @op:Setup.saveSettings @negative
  Scenario: A value that does not fit is caught on the step
    Given an admin has the Console open on Settings
    When the admin types "lots" for Small Group Size and saves
    Then the step shows the message for "PW_Error_Set_Bad_Value"
    And Portwood Settings keeps its old Small Group Size

  @card:SET-005 @api @ui @op:Setup.buildEmbedSnippet @negative
  Scenario: The embed snippet before the portal exists says what to do
    Given the portal site "PW_Volunteer_Portal" does not exist
    And an admin has the Console open on Settings
    When the admin opens Website sign-up
    Then the step shows the message for "PW_Error_Set_Site_Missing"
    And no Copy button is shown

  @card:SET-005 @api @ui @op:Setup.getSettings @negative @security
  Scenario: A coordinator cannot change settings
    Given a coordinator has the Console open on Settings
    When the coordinator turns on Events and saves
    Then the step shows the message for "PW_Error_Set_Not_Admin"
    And Portwood Settings is unchanged

  @card:SET-005 @ui @a11y
  Scenario: Settings works with the keyboard alone
    Given an admin has the Console open on Settings
    When the admin turns a feature on and saves using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And every switch says on or off in words, not only by color
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # SET-007 Sample data loader: the plan as a static resource
  # ---------------------------------------------------------------------------------------------

  @card:SET-007 @api
  Scenario: The sample-data plan ships inside the package
    Given the model generator has run
    Then the static resource PW_SampleDataPlan holds the same objects, counts, and rules as score/model/generated/sample-data-plan.json, and the word lists the rules draw from
    And running the generator again changes nothing
    And loading sample data in an org makes no outside connection

  @card:SET-007 @api
  Scenario: The plan reader gives the objects parents first
    Given an admin
    When PW_SampleDataPlanReader reads PW_SampleDataPlan
    Then every object comes after the objects its parent rules point to
    And each object has its plan count and a rule for each field the plan fills
    And reading the plan uses at most 1 SOQL query and 2000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # SET-008 Sample data loader: the job and the basic rules
  # ---------------------------------------------------------------------------------------------

  @card:SET-008 @api
  Scenario: The sample data job loads the plan in steps
    Given an admin and an org with no Portwood programs
    When PW_SampleDataJob runs for the "Small" size with seed 42
    Then each run inserts one step of records within normal limits and queues the next run
    And parents are inserted before their children, so every parent rule points to a sample record
    And running it again with seed 42 in a fresh org gives the same records

  @card:SET-008 @api @negative
  Scenario: A failed step stops the job and is logged
    Given a sample data job whose next step fails on a validation rule
    When that step runs
    Then the job queues no further run
    And a PW_ErrorLog event names the object and the step

  # ---------------------------------------------------------------------------------------------
  # SET-009 Sample data loader: people, places, and words
  # ---------------------------------------------------------------------------------------------

  @card:SET-009 @api
  Scenario: Sample people look real and are safe to email
    Given an admin
    When the sample data job makes 200 Contacts
    Then every Contact has a first name, a last name, and an email ending in "@example.org"
    And every phone number is in the 555-01xx range
    And every address has a street, a city, a state, and a postal code

  @card:SET-009 @api
  Scenario: Sample households and guardians hang together
    Given an admin
    When the sample data job makes the plan's households
    Then the people of a household share one last name and one street
    And every sample person under 18 has a guardian who is an adult in the same household

  # ---------------------------------------------------------------------------------------------
  # SET-010 Sample data loader: planned counts and the Load button
  # ---------------------------------------------------------------------------------------------

  @card:SET-010 @api @op:Setup.loadSampleData
  Scenario: Load realistic sample programs, shifts, volunteers, and hours through the sample data generator
    Given an admin
    And the org has no Portwood programs
    When the admin loads the "Small" sample data
    Then the answer is the number of records that will be loaded, greater than 0
    And PW_SampleDataJob is queued
    And when the job finishes, the org has sample programs with roles, upcoming shifts, volunteers, and approved hours
    And every sample record follows the sample-data plan
      """
      score/model/generated/sample-data-plan.json
      """
    And the call stays within 4 SOQL queries, 2 DML statements, and 1000 ms of CPU

  @card:SET-010 @api @op:Setup.loadSampleData
  Scenario: The planned count matches what the job loads
    Given an admin in a fresh org
    When the admin loads the "Small" sample data and the job finishes
    Then the number of sample records loaded matches the answer, give or take records a rule leaves blank
    And loading again while a sample data job is still running is refused with "PW_Error_Validation"

  @card:SET-013 @api @op:Setup.verifySetupStep @negative
  Scenario: Provider requests are not ready when a request is still unsent after its first retry
    Given an admin
    And the Payments slot uses the "Demo" adapter
    And an Outgoing Provider Request saved an hour ago with Send Attempts 1 and Sent On blank
    When the admin checks the ProviderRequests step
    Then the answer is a SetupCheckResult for stepKey "ProviderRequests" with passed false
    And its messageKey names a label that tells the admin to add Outgoing Provider Request in Setup, Change Data Capture
    And getSetupStatus shows the step not done, with setupUrl "/lightning/setup/CdcObjectEnablement/home"

  @card:SET-013 @api @op:Setup.verifySetupStep
  Scenario: The provider requests step is done when no request is waiting
    Given an admin
    And the Payments slot uses the "Demo" adapter
    And every Outgoing Provider Request has Sent On set
    When the admin checks the ProviderRequests step
    Then the answer is a SetupCheckResult for stepKey "ProviderRequests" with passed true

  @card:SET-014 @ui @op:Setup.verifySetupStep
  Scenario: The provider requests step sends the admin to Change Data Capture
    Given an admin signed in to the Console
    When the admin opens Set up Portwood and goes to the Provider requests step
    Then the step explains in plain words why Portwood needs Change Data Capture on Outgoing Provider Request, and how to free a slot
    And its Open Change Data Capture link goes to "/lightning/setup/CdcObjectEnablement/home"
    And clicking Check shows what verifySetupStep found, in words

  @card:SET-015 @api
  Scenario: The seed puts every group's leader in the group
    Given a scratch org loaded with npm run seed
    Then every Volunteer Group with a Leader has a Group Member record for that Leader with Member Type "Leader"
    And no group has a second Leader member

  @card:SET-015 @api
  Scenario: The seed gives each corporate partner a few employees
    Given a scratch org loaded with npm run seed
    Then every Account with Corporate Partner checked has 3 to 5 adult Contacts whose Account it is
    And its Partner Contact is one of them
    And every Company Team group with that Account is led by, and made of, those employees

  @card:SET-015 @api
  Scenario: The seed adds up hours after it loads
    Given a scratch org loaded with npm run seed
    Then Contacts with approved hours this year have Hours This Year above 0
    And each Volunteer Group's Hours This Year is the sum of its members' Hours This Year

  @card:SET-016 @api
  Scenario: Sample data loaded in Set up Portwood has leaders in their groups, partner employees, and hours added up
    Given an admin
    When the admin loads Small sample data and the job finishes
    Then every group's Leader is a Leader member of it
    And every Corporate Partner account has 3 to 5 adult employees, including its Partner Contact
    And Contacts and groups show Hours This Year without waiting for the night

  @card:SET-017 @api
  Scenario: The seed saves guarded records with their sampled statuses
    Given a scratch org with Portwood and force-app/scratch-only deployed, including the triggers PW_BackgroundCheckGuard and PW_ExpenseClaimGuard
    When the maintainer runs npm run seed with --reset
    Then the load finishes, and the Background Checks and Expense Claims keep their sampled statuses
    And a staff user with the "Portwood Safety Officer" permission set group still cannot change a check's Status straight on the record

  @card:SET-017 @api @security
  Scenario: Only the seed saves guarded records past the guard, and never from the package
    Given the scratch-only class PW_SeedGuardedRecords is in the org
    When a staff user without Modify All Data posts Background Checks to it
    Then the answer is 403 and nothing is saved
    When an admin posts Contacts to it
    Then the answer is 400 and nothing is saved
    And no file under force-app/core or force-app/portal holds PW_SeedGuardedRecords

  @card:SET-017 @api
  Scenario: A fresh seed has background checks with and without consent
    Given a fresh scratch org with Portwood
    When the maintainer runs npm run seed --reset
    Then every Background Check past Consent Needed has an Authorization Form on the Background Check Form and an Authorized On 1 to 20 days ago
    And at least one Consent Needed check has consent and at least one does not
    And a safety officer can start checks for the Consent Needed checks with consent, and the others get the consent form first

  # SET-018 and SET-019: Portwood's scheduled jobs (A56)
  @card:SET-018 @api @op:Setup.listScheduledJobs
  Scenario: An admin sees which Portwood jobs are scheduled
    Given an admin
    And the job catalog holds PW_IdentityCleanupJob, scheduled, and PW_HoursRollupJob, not scheduled
    When the admin calls Setup.listScheduledJobs
    Then the answer lists both jobs by class name, each with its cron expression
    And PW_IdentityCleanupJob is scheduled with its next run, and PW_HoursRollupJob is not
      """
      ScheduledJobView = { className, cronExpression, scheduled, nextRunAt }
      """

  @card:SET-018 @api @op:Setup.scheduleJob
  Scenario: An admin schedules a Portwood job
    Given an admin and PW_HoursRollupJob, not scheduled
    When the admin calls Setup.scheduleJob with className "PW_HoursRollupJob"
    Then the answer shows it scheduled, with its next run
    And it is scheduled as PW_ScheduledWork under the name "Portwood: PW_HoursRollupJob"
    And calling Setup.scheduleJob for it again leaves that one schedule as it is

  @card:SET-018 @api @op:Setup.stopAllJobs
  Scenario: An admin stops every Portwood job before an upgrade
    Given an admin, and PW_IdentityCleanupJob and PW_HoursRollupJob scheduled
    When the admin calls Setup.stopAllJobs
    Then the answer lists both jobs, now stopped
    And no Portwood job is scheduled, and jobs scheduled under another name are unchanged

  @card:SET-018 @api @op:Setup.stopAllJobs @negative @security
  Scenario: A coordinator cannot stop Portwood jobs
    Given "Casey Coordinator" with the "Portwood Coordinator" permission set group, and PW_IdentityCleanupJob scheduled
    When Casey calls Setup.stopAllJobs
    Then the call is refused with "PW_Error_Set_Not_Admin"
    And PW_IdentityCleanupJob is still scheduled

  @card:SET-019 @ui
  Scenario: An admin turns on every Portwood job
    Given an admin on Scheduled jobs, where every job is off
    When the admin clicks Turn on all
    Then every job shows as on, with its next run, in plain words

  @card:SET-019 @ui
  Scenario: An admin stops the jobs for an upgrade and turns the same ones back on
    Given an admin on Scheduled jobs, with PW_IdentityCleanupJob on and PW_HoursRollupJob off
    When the admin clicks Stop all for an upgrade and confirms the question
    Then every job shows as off
    When the admin later clicks Turn them back on
    Then PW_IdentityCleanupJob is on again and PW_HoursRollupJob is still off
