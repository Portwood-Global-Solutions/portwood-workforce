// Regression script for SET-001 (API, through the Apex REST resources): Setup service: wizard.
// Skeleton written by tools/generators/regression from the @card:SET-001 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-001 Setup service: wizard', () => {
    test.fixme('Where Set up Portwood stands @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.getSetupStatus
        // Given an admin
        //   """
        //   User with the PW_Admin permission set group
        //   """
        // And Portwood Settings has Organization Name "Riverside Food Bank" and Sign-In Mode "Small"
        //   """
        //   PW_Settings__mdt.Default.PW_Org_Display_Name__c = Riverside Food Bank
        //   PW_Settings__mdt.Default.PW_Identity_Mode__c = Small
        //   """
        // And the org has one Active program "Food Rescue" and one Active waiver template "Adult Waiver"
        // And the portal site is not there yet, because Digital Experiences is not turned on
        // When the admin opens Set up Portwood
        // Then the answer is a SetupStatus with identityMode "Small"
        // And it has one step for each of Organization, SignIn, Features, Sender, FirstProgram, FirstWaiver, Portal, Permissions, SampleData, and Documents
        // And the Organization, FirstProgram, and FirstWaiver steps are done
        // And the Portal step is not done and carries a setupUrl that opens the Digital Experiences page in Salesforce Setup
        // And every step carries a labelKey for its plain-language title
        // And percentComplete is the share of done steps, rounded down
        // And portalUrl is empty, because there is no portal site yet
    });

    test.fixme(
        'Get setup status is refused: Only a Portwood admin can change setup @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.getSetupStatus @negative @security
            // Given a coordinator
            //   """
            //   User with the PW_Coordinator permission set group and not PW_Admin
            //   """
            // When the coordinator opens Set up Portwood
            // Then the call is refused with "PW_Error_Set_Not_Admin"
            // And no setup step is in the answer
        }
    );

    test.fixme(
        'Setup status shows nothing to a user without a Portwood permission set @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.getSetupStatus @negative @security
            // Given a user with no Portwood permission set
            // When that user opens Set up Portwood
            // Then the call is refused
            // And no record is read or changed
        }
    );

    test.fixme(
        'Save the organization, logo, sign-in mode, sender, and time zone @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.saveOrgProfile
            // Given an admin
            // And a verified org-wide email address "volunteer@example.org"
            //   """
            //   OrgWideEmailAddress (Address = volunteer@example.org, verified)
            //   """
            // When the admin saves the organization profile:
            //   """
            //   {
            //     "input": {
            //       "organizationName": "Riverside Food Bank",
            //       "logo": { "fileName": "logo.png", "fileBase64": "<a small PNG>" },
            //       "identityMode": "Small",
            //       "senderAddressId": "{volunteer@example.org}",
            //       "timeZone": "America/Chicago"
            //     }
            //   }
            //   """
            // Then a file "logo.png" is saved for the portal logo
            //   """
            //   ContentVersion (Title = logo, PathOnClient = logo.png)
            //   """
            // And the answer has a deploymentId and pending true
            // And the background deployment sets Organization Name "Riverside Food Bank", Sign-In Mode "Small", and Default Time Zone "America/Chicago" on Portwood Settings
            //   """
            //   PW_Settings__mdt.Default: PW_Org_Display_Name__c, PW_Identity_Mode__c, PW_Default_Time_Zone__c
            //   """
            // And emails Portwood sends come from "volunteer@example.org"
            //   """
            //   PW_Settings__mdt.Default.PW_Sender_Email__c = volunteer@example.org; PW_Logo_File__c = the new ContentVersion Id
            //   """
        }
    );

    test.fixme('Save the organization is refused when the name is blank @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.saveOrgProfile @negative
        // Given an admin
        // When the admin saves the organization profile with an empty organization name and time zone "America/Chicago"
        // Then the call is refused with "PW_Error_Validation"
        // And no file is saved and no deployment starts
    });

    test.fixme(
        'Save the organization is refused for a time zone that does not exist @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.saveOrgProfile @negative
            // Given an admin
            // When the admin saves the organization profile with name "Riverside Food Bank" and time zone "Mars/Olympus"
            // Then the call is refused with "PW_Error_Validation"
            // And no deployment starts
        }
    );

    test.fixme('Save the organization is refused for a coordinator @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.saveOrgProfile @negative @security
        // Given a coordinator
        // When the coordinator saves the organization profile with name "Riverside Food Bank" and time zone "America/Chicago"
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And no file is saved and no deployment starts
    });

    test.fixme(
        'Check that a Salesforce click (for example turning on Digital Experiences) worked @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.verifySetupStep
            // Given an admin
            // And Digital Experiences is turned on and the portal site "PW_Volunteer_Portal" exists
            //   """
            //   Network (Name = PW_Volunteer_Portal, UrlPathPrefix = volunteer)
            //   """
            // When the admin checks the Portal step
            // Then the answer is a SetupCheckResult for stepKey "Portal" with passed true
            // And its messageKey names a label that says the step worked
        }
    );

    test.fixme('A step check that did not pass says what to fix @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.verifySetupStep
        // Given an admin
        // And the portal site "PW_Volunteer_Portal" does not exist
        // When the admin checks the Portal step
        // Then the answer is a SetupCheckResult for stepKey "Portal" with passed false
        // And its messageKey names a label that tells the admin to turn on Digital Experiences
        // And nothing is changed
    });

    test.fixme(
        'Check a setup step is refused for a step that does not exist @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.verifySetupStep @negative
            // Given an admin
            // When the admin checks a step named "Bogus"
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('Give users Portwood permission set groups @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.assignPermissions
        // Given an admin
        // And staff users "Cara Diaz" and "Dev Shah" with no Portwood permission set group
        // When the admin gives Cara the "PW_Coordinator" group and Dev the "PW_Shift_Lead" group
        //   """
        //   { "assignments": [
        //       { "userId": "{Cara Diaz}", "groupName": "PW_Coordinator" },
        //       { "userId": "{Dev Shah}", "groupName": "PW_Shift_Lead" } ] }
        //   """
        // Then Cara has a PermissionSetAssignment for the "PW_Coordinator" permission set group (label "Portwood Coordinator")
        // And Dev has a PermissionSetAssignment for the "PW_Shift_Lead" permission set group
        // And the answer has 2 RecordResults with success true
    });

    test.fixme(
        'One user who cannot be found does not stop the other assignments @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.assignPermissions @negative
            // Given an admin
            // And a staff user "Cara Diaz" and an inactive user "Dev Shah"
            // When the admin gives Cara and Dev the "PW_Coordinator" group in one call
            // Then Cara has a PermissionSetAssignment for the "PW_Coordinator" permission set group
            // And the answer has 2 RecordResults: Cara's with success true, and Dev's with success false and errorKey "PW_Error_Not_Found"
            // And Dev has no new PermissionSetAssignment
        }
    );

    test.fixme('A group outside the Portwood groups is refused @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.assignPermissions @negative
        // Given an admin
        // And a staff user "Cara Diaz"
        // When the admin gives Cara a group named "System_Admin_Everything"
        // Then the call is refused with status 400, because groupName must be one of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, PW_Chapter_Coordinator, or PW_Safety_Officer
        // And Cara has no new PermissionSetAssignment
    });

    test.fixme(
        'Give permission set groups is refused for more than 200 people @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.assignPermissions @negative
            // Given an admin
            // And 201 staff users
            // When the admin gives all 201 users the "PW_Coordinator" group in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no PermissionSetAssignment is created
        }
    );

    test.fixme('A coordinator cannot give out permission set groups @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.assignPermissions @negative @security
        // Given a coordinator
        // And a staff user "Dev Shah"
        // When the coordinator gives Dev the "PW_Admin" group
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And Dev has no new PermissionSetAssignment
    });

    test.fixme('Give 200 people a permission set group in one call @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.assignPermissions @bulk
        // Given an admin
        // And 200 staff users with no Portwood permission set group
        // When the admin gives all 200 users the "PW_Coordinator" group in one call
        // Then each of the 200 users has a PermissionSetAssignment for the "PW_Coordinator" group
        // And the answer has 200 RecordResults with success true
        // And the call stays within 3 SOQL queries, 1 DML statement, and 800 ms of CPU
    });

    test.fixme(
        'Load realistic sample programs, shifts, volunteers, and hours through the sample data generator @card:SET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-001 @api @op:Setup.loadSampleData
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

    test.fixme('Load sample data is refused for a coordinator @card:SET-001', { tag: '@api' }, async () => {
        // Tags: @card:SET-001 @api @op:Setup.loadSampleData @negative @security
        // Given a coordinator
        // When the coordinator loads the "Small" sample data
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And no Program is created
    });
});
