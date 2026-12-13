// Regression script for SCR-003 (UI, through the screens): Set up screening steps.
// Skeleton written by tools/generators/regression from the @card:SCR-003 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-003 Set up screening steps', () => {
    test.fixme('An admin saves a plan with an interview and two references @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan
        // Given an admin has the Console open on New Plan
        //   """
        //   {{org}}/lightning/n/PW_Console#/screening/plans/new
        //   """
        // And a program "Youth Mentoring" with a role "Mentor"
        // When the admin names the plan "Mentor Screening", adds an Interview step and a Reference step needing 2 references, picks the role "Mentor", and clicks Save on the review step
        // Then the review step read back "Interview, then 2 references" before Save
        // And a Screening Plan "Mentor Screening" exists for "Mentor" with an "Interview" step (Order 1) and a "Reference" step (Order 2) with References Needed 2
        // And the screen says the plan is saved
    });

    test.fixme('A plan needs at least one step @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @negative
        // Given an admin has the Console open on New Plan
        // When the admin names the plan "Empty Plan", adds no steps, and presses the blue button on the Steps step
        // Then the Steps step shows the message for "PW_Error_Scr_Plan_Has_No_Steps"
        // And the wizard stays on the Steps step
        // And no Screening Plan is saved
    });

    test.fixme('Roles using the plan show it @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @op:Screening.listPlans @op:Screening.getBoard
        // Given an admin has the Console open on New Plan
        // And a program "Youth Mentoring" with roles "Mentor" and "Tutor"
        // When the admin saves the plan "Mentor Screening" with an Interview step for the role "Mentor"
        // Then the role "Mentor" shows "Mentor Screening" as its screening plan
        // And the role "Tutor" shows no screening plan
        // And the board for "Mentor Screening" opens with an "Interview" column
    });

    test.fixme('The plan wizard reaches Save with the blue button alone @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan
        // Given an admin has the Console open on New Plan
        // When the admin gives only the required answers and presses only the blue button
        // Then the wizard reaches the review step and Save calls Screening.savePlan once
    });

    test.fixme('Stop keeps the plan wizard as a draft @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @ui @op:Setup.saveWizardDraft
        // Given an admin has the Console open on New Plan
        // And the admin has named the plan "Mentor Screening" and added an Interview step
        // When the admin presses Stop
        // Then a Wizard Draft for the plan wizard is saved at the Steps step
        //   """
        //   Setup.saveWizardDraft; PW_Wizard_Draft__c (PW_Wizard_Name__c, PW_Step__c = the Steps step's key, PW_State_Json__c)
        //   """
        // And reopening New Plan from Home resumes at the Steps step with the Interview step filled in
        // And Back is a plain link, not a button
    });

    test.fixme('A plan with no name says what to fix @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @negative
        // Given an admin has the Console open on New Plan
        // When the admin leaves the name blank, adds an Interview step, and clicks Save on the review step
        // Then the step shows the message for "PW_Error_Validation"
        // And no Screening Plan is saved
    });

    test.fixme('A plan with 200 people on its first step stays usable @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @ui @op:Screening.getBoard @bulk
        // Given an admin has the Console open on Screening
        // And a plan "Mentor Screening" with 200 volunteers on its "Interview" step
        // When the admin opens the board for "Mentor Screening"
        // Then the "Interview" column shows the people a page at a time, longest waiting first
        // And the admin can reach every page and every card with the keyboard alone
    });

    test.fixme('The plan wizard works with the keyboard alone @card:SCR-003', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-003 @ui @a11y
        // Given an admin has the Console open on New Plan
        // When the admin builds and saves a plan using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And axe finds no WCAG 2.1 AA violations on any step of the wizard
    });
});
