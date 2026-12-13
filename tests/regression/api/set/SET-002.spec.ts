// Regression script for SET-002 (API, through the Apex REST resources): Setup service: settings.
// Skeleton written by tools/generators/regression from the @card:SET-002 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-002 Setup service: settings', () => {
    test.fixme('Portwood Settings and feature switches @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.getSettings
        // Given an admin
        // And Portwood Settings has these values:
        //   | Setting              | Value       |
        //   | Sign-In Mode         | Small       |
        //   | Who Approves Hours   | Coordinator |
        //   | Waitlists On         | true        |
        //   | Small Group Size     | 5           |
        //   | Value of an Hour     | 33.49       |
        //   | Events On            | false       |
        //   | Training On          | true        |
        // And those settings are these fields
        //   """
        //   PW_Settings__mdt.Default: PW_Identity_Mode__c, PW_Hours_Approval_Mode__c, PW_Waitlist_Enabled__c,
        //   PW_Small_Group_Threshold__c, PW_Volunteer_Hour_Value__c, PW_Events_Enabled__c, PW_Training_Enabled__c
        //   """
        // When the admin opens Portwood Settings
        // Then the answer is a SettingsView with identityMode "Small", hoursApprovalMode "Coordinator", waitlistEnabled true, smallGroupThreshold 5, and volunteerHourValue 33.49
        // And its features list Events as off and Training as on
        // And its values carry every setting by setting key, such as firstReminderHours "48" and secondReminderHours "3"
    });

    test.fixme(
        'Portwood Settings shows nothing to a user without a Portwood permission set @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.getSettings @negative @security
            // Given a user with no Portwood permission set
            // When that user opens Portwood Settings
            // Then the call is refused
            // And no setting is in the answer
        }
    );

    test.fixme(
        'Change settings (deployed in the background, since they are custom metadata) @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.saveSettings
            // Given an admin
            // And Portwood Settings has Who Approves Hours "Automatic" and Small Group Size 5
            // When the admin saves these changes:
            //   """
            //   { "changes": [
            //       { "settingKey": "hoursApprovalMode", "value": "Coordinator" },
            //       { "settingKey": "smallGroupThreshold", "value": "10" } ] }
            //   """
            // Then the answer has a deploymentId and pending true
            // And when the background deployment finishes, Portwood Settings has Who Approves Hours "Coordinator" and Small Group Size 10
            //   """
            //   PW_Settings__mdt.Default.PW_Hours_Approval_Mode__c = Coordinator
            //   PW_Settings__mdt.Default.PW_Small_Group_Threshold__c = 10
            //   """
            // And the call stays within 1 SOQL query, 0 DML statements, and 1500 ms of CPU
        }
    );

    test.fixme("Save settings is refused: We don't know that setting @card:SET-002", { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.saveSettings @negative
        // Given an admin
        // When the admin saves a change to a setting named "favoriteColor" with value "blue"
        // Then the call is refused with "PW_Error_Set_Unknown_Setting"
        // And no deployment starts
    });

    test.fixme(
        "Save settings is refused: That value doesn't fit this setting @card:SET-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.saveSettings @negative
            // Given an admin
            // When the admin saves a change to "smallGroupThreshold" with value "lots"
            // Then the call is refused with "PW_Error_Set_Bad_Value"
            // And no deployment starts
            // And Portwood Settings still has its old Small Group Size
        }
    );

    test.fixme('One bad value stops the whole settings change @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.saveSettings @negative
        // Given an admin
        // When the admin saves "hoursApprovalMode" as "Coordinator" and "volunteerHourValue" as "-5" in one call
        // Then the call is refused with "PW_Error_Set_Bad_Value"
        // And no deployment starts, so Who Approves Hours is unchanged too
    });

    test.fixme('Save settings is refused for a coordinator @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.saveSettings @negative @security
        // Given a coordinator
        // When the coordinator saves "waitlistEnabled" as "false"
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And no deployment starts
    });

    test.fixme('Save 50 setting changes in one call @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.saveSettings @bulk
        // Given an admin
        // And 50 changes, each to a different setting key with a value that fits it
        // When the admin saves all 50 changes in one call
        // Then the answer has one deploymentId and pending true
        // And the one background deployment carries all 50 changes
        // And the call stays within 1 SOQL query, 0 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'Switch parts of Portwood on or off; menus show only what is on @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.setFeatures
            // Given an admin
            // And Portwood Settings has Events On false and Training On true
            // When the admin switches Events on and Training off
            //   """
            //   { "toggles": [ { "featureKey": "events", "enabled": true }, { "featureKey": "training", "enabled": false } ] }
            //   """
            // Then the answer has a deploymentId and pending true
            // And when the background deployment finishes, Portwood Settings has Events On true and Training On false
            //   """
            //   PW_Settings__mdt.Default.PW_Events_Enabled__c = true
            //   PW_Settings__mdt.Default.PW_Training_Enabled__c = false
            //   """
            // And getSettings then lists Events as on and Training as off, so the Console menu shows Events and hides Training
        }
    );

    test.fixme(
        'Switch features is refused for a part of Portwood that does not exist @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.setFeatures @negative
            // Given an admin
            // When the admin switches on a feature named "teleporter"
            // Then the call is refused with "PW_Error_Set_Unknown_Setting"
            // And no deployment starts
        }
    );

    test.fixme('Switch features is refused for a coordinator @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.setFeatures @negative @security
        // Given a coordinator
        // When the coordinator switches Events on
        // Then the call is refused with "PW_Error_Set_Not_Admin"
        // And no deployment starts
    });

    test.fixme('Switch every part of Portwood in one call @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.setFeatures @bulk
        // Given an admin
        // And 18 toggles: each of the 9 feature keys switched off and then on
        //   """
        //   chapters, events, screening, training, stipends, kiosk, leaderboard, waitlist, autoFill
        //   """
        // When the admin sends all 18 toggles in one call
        // Then the answer has one deploymentId and pending true
        // And when the background deployment finishes, every feature is on, because the last toggle for each feature wins
        // And the call stays within 1 SOQL query, 0 DML statements, and 1000 ms of CPU
    });

    test.fixme(
        'Write the website sign-up snippet the admin pastes into their own site @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.buildEmbedSnippet
            // Given an admin
            // And the portal site "PW_Volunteer_Portal" exists with URL prefix "volunteer"
            // When the admin asks for the "Frame" snippet
            // Then the answer is an HTML snippet with one frame whose address is the portal site's open-shifts page
            // And the snippet names no host other than the org's own portal site
            // And the snippet loads no script, font, or style from anywhere else
            // And the call stays within 3 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'Write the embed snippet is refused before the portal site exists @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.buildEmbedSnippet @negative
            // Given an admin
            // And the portal site "PW_Volunteer_Portal" does not exist
            // When the admin asks for the "Frame" snippet
            // Then the call is refused with "PW_Error_Set_Site_Missing"
        }
    );

    test.fixme('A settings save says when it is saved or why it failed @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.getSettingsSaveStatus
        // Given an admin who saved a setting change and got a deploymentId
        // When the admin asks for the save's status
        // Then the answer has state "Saving" while no Portwood Error Log entry has that deploymentId as its Context ID
        // And it has state "Saved" once the deployment's callback writes an INFO entry for it
        // And it has state "Failed" with messageKey "PW_Error_Set_Save_Failed" once the callback writes an ERROR entry for it
        // And the call stays within 1 SOQL query and 0 DML statements
    });

    test.fixme(
        'Save settings is refused when the org does not let Apex deploy @card:SET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-002 @api @op:Setup.saveSettings @negative
            // Given an admin
            // And the org refuses metadata deployments from Apex
            // When the admin saves Who Approves Hours "Coordinator"
            // Then the call is refused with "PW_Error_Set_Save_Failed"
            // And Portwood Settings keeps its old Who Approves Hours
        }
    );

    test.fixme("The portal's logo, colors, and name @card:SET-002", { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.getPortalBranding @public
        // Given Portwood Settings has Organization Name "Riverside Food Bank" and Brand Color "#1B5E8C"
        //   """
        //   PW_Settings__mdt.Default.PW_Org_Display_Name__c = Riverside Food Bank
        //   PW_Settings__mdt.Default.PW_Brand_Color__c = #1B5E8C
        //   """
        // And the admin saved a portal logo
        // And nobody is signed in to the portal
        // When a visitor's browser asks for the portal branding with no session
        //   """
        //   POST /services/apexrest/portwood/v1/setup/getPortalBranding  {}
        //   """
        // Then the answer has organizationName "Riverside Food Bank", primaryColor "#1B5E8C", an accentColor, a logoUrl, and giveEnabled
        // And the answer holds only those five fields: no Help Email, no settings, no record Ids, and no user names
    });

    test.fixme('Portal branding with no logo still answers safely @card:SET-002', { tag: '@api' }, async () => {
        // Tags: @card:SET-002 @api @op:Setup.getPortalBranding @public @security
        // Given Portwood Settings has Organization Name "Riverside Food Bank" and no portal logo
        // When a visitor's browser asks for the portal branding with no session
        // Then the answer has organizationName "Riverside Food Bank" and no logoUrl
        // And the call stays within 2 SOQL queries, 0 DML statements, and 200 ms of CPU
    });
});
