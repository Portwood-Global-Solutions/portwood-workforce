// Regression script for SET-003 (API, through the Apex REST resources): Setup service: drafts.
// Skeleton written by tools/generators/regression from the @card:SET-003 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-003 Setup service: drafts', () => {
    test.fixme("Save a wizard's place when someone presses Stop @card:SET-003", { tag: '@api' }, async () => {
        // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft
        // Given an admin
        // When the admin presses Stop on step "Sender" of Set up Portwood:
        //   """
        //   { "input": {
        //       "wizardKey": "setup-wizard",
        //       "title": "Finish setting up Portwood",
        //       "stepKey": "Sender",
        //       "payloadJson": "{\"organizationName\":\"Riverside Food Bank\",\"identityMode\":\"Small\"}" } }
        //   """
        // Then a Wizard Draft exists with Wizard "setup-wizard", Title "Finish setting up Portwood", and the answers saved
        //   """
        //   PW_Wizard_Draft__c (PW_Wizard_Name__c, PW_Title__c, PW_Step__c = Sender, PW_State_Json__c), owned by the admin
        //   """
        // And the answer is a WizardDraftView with a draftId, stepKey "Sender", the same payloadJson, an updatedAt of now, and ownerName the admin's name
    });

    test.fixme('Pressing Stop again updates the same draft @card:SET-003', { tag: '@api' }, async () => {
        // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft
        // Given an admin with a Wizard Draft for "setup-wizard" stopped on step "Sender"
        // When the admin presses Stop on step "Portal" of the same draft
        // Then there is still exactly one Wizard Draft for "setup-wizard"
        // And it is on step "Portal" with the new answers
    });

    test.fixme(
        'Save wizard draft is refused when the wizard name is blank @card:SET-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft @negative
            // Given an admin
            // When the admin saves a draft with an empty wizardKey and title "Finish setting up Portwood"
            // Then the call is refused with "PW_Error_Validation"
            // And no Wizard Draft is saved
        }
    );

    test.fixme(
        'Save wizard draft is refused: Someone finished or deleted this draft @card:SET-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft @negative
            // Given an admin with a Wizard Draft for "setup-wizard"
            // And another admin threw that draft away
            // When the first admin presses Stop on that draft again
            // Then the call is refused with "PW_Error_Set_Draft_Gone"
            // And no new Wizard Draft is made in its place
        }
    );

    test.fixme(
        'Save wizard draft changes nothing for a user without a Portwood permission set @card:SET-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft @negative @security
            // Given a user with no Portwood permission set
            // When that user saves a draft for "setup-wizard"
            // Then the call is refused
            // And no Wizard Draft is saved
        }
    );

    test.fixme(
        'Saving a draft stays inside its budget with 200 drafts in the org @card:SET-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-003 @api @op:Setup.saveWizardDraft @bulk
            // Given an admin
            // And 200 Wizard Drafts already in the org
            // When the admin presses Stop on step "Sender" of a new Set up Portwood draft
            // Then one more Wizard Draft is saved
            // And the call stays within 1 SOQL query, 1 DML statement, and 300 ms of CPU
        }
    );

    test.fixme('Unfinished wizards, for Home @card:SET-003', { tag: '@api' }, async () => {
        // Tags: @card:SET-003 @api @op:Setup.listWizardDrafts
        // Given an admin
        // And these Wizard Drafts:
        //   | Wizard        | Title                             | Step   | Saved         |
        //   | setup-wizard  | Finish setting up Portwood        | Sender | 2 days ago    |
        //   | program-wizard| Finish setting up Spring Food Drive | Roles | 1 hour ago    |
        // When the admin opens Home
        // Then the answer has 2 WizardDraftViews, newest first: "Finish setting up Spring Food Drive", then "Finish setting up Portwood"
        // And each carries its wizardKey, stepKey, payloadJson, updatedAt, and ownerName
    });

    test.fixme('Throw away an unfinished wizard @card:SET-003', { tag: '@api' }, async () => {
        // Tags: @card:SET-003 @api @op:Setup.discardWizardDraft
        // Given an admin
        // And Wizard Drafts "Finish setting up Portwood" and "Finish setting up Spring Food Drive"
        // When the admin throws away "Finish setting up Portwood"
        // Then that Wizard Draft is deleted
        // And the answer lists only "Finish setting up Spring Food Drive"
    });

    test.fixme(
        'Throwing away a draft someone already threw away is refused @card:SET-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-003 @api @op:Setup.discardWizardDraft @negative
            // Given an admin with a Wizard Draft that another admin already threw away
            // When the admin throws that draft away
            // Then the call is refused with "PW_Error_Set_Draft_Gone"
        }
    );
});
