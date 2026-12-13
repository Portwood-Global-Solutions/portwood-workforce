// Regression script for WVR-003 (API, through the Apex REST resources): Create a waiver.
// Skeleton written by tools/generators/regression from the @card:WVR-003 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-003 Create a waiver', () => {
    test.fixme('An admin activates a yearly waiver for one program @card:WVR-003', { tag: '@api' }, async () => {
        // Tags: @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
        // Given an admin has the Console open on New Waiver
        //   """
        //   {{org}}/lightning/n/PW_Console#/waivers/new
        //   """
        // And a Program "Food Rescue" with a Role "Food Sort"
        // When the admin types the waiver text, picks "Food Rescue", picks "Every year", reviews it, and clicks Activate
        // Then a Waiver Template exists with Status "Active", Version 1, and Valid For (Months) 12
        // And the "Food Rescue" roles require it through an active Requirement of Type "Waiver"
        //   """
        //   WaiverDraft.programIds = [Food Rescue]; one PW_Requirement__c (PW_Requirement_Type__c = Waiver, PW_Waiver_Template__c = this version)
        //   and a PW_Role_Requirement__c for "Food Sort"
        //   """
        // And the Waivers screen lists it as live
    });

    test.fixme(
        'A new version keeps the old signatures for the old version @card:WVR-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-003 @api @ui @op:Waiver.listTemplates @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
            // Given an admin has the Console open on Waivers
            // And an Active "Warehouse Waiver" version 1 that Ana Ruiz and Ben Cole signed
            // When the admin edits the text of "Warehouse Waiver", reviews it, and clicks Activate
            // Then the Waivers screen shows version 2 as live and version 1 as retired with 2 signatures
            // And Ana's and Ben's signatures still point to version 1
            // And the Waiver Requirement now points to version 2, with the same roles
        }
    );

    test.fixme('A waiver with no text cannot be activated @card:WVR-003', { tag: '@api' }, async () => {
        // Tags: @card:WVR-003 @api @ui @op:Waiver.activateTemplate @negative
        // Given an admin has the Console open on New Waiver
        // When the admin leaves the text empty and tries to move on
        // Then the step shows the message for "PW_Error_Wvr_Empty_Body"
        // And no Waiver Template becomes "Active"
    });

    test.fixme('A waiver with no name says what to fix @card:WVR-003', { tag: '@api' }, async () => {
        // Tags: @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @negative
        // Given an admin has the Console open on New Waiver
        // When the admin types the text, leaves the name blank, and clicks Activate on the review step
        // Then the step shows the message for "PW_Error_Validation"
    });

    test.fixme(
        'The waiver wizard reaches Activate with only the required answers @card:WVR-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft
            // Given an admin has the Console open on New Waiver
            // When the admin gives only the required answers and presses only the blue button on every step
            // Then the wizard reaches the review step and Activate
            // And Waiver.saveTemplateDraft was called with the answers
        }
    );

    test.fixme(
        'Stop saves the waiver draft and the wizard opens where it stopped @card:WVR-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @op:Setup.saveWizardDraft
            // Given an admin has the Console open on New Waiver
            // And the admin has typed the waiver text
            // When the admin clicks Stop
            // Then a draft Waiver Template is saved with the text
            // And a Wizard Draft for the waiver wizard records the step through Setup.saveWizardDraft
            // And reopening the wizard from Home starts on the step after the text, with the text filled in
            // And Back on every step is a plain link, not a button
        }
    );
});
