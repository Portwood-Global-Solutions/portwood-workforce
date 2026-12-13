// Regression script for SCR-003 (API, through the Apex REST resources): Set up screening steps.
// Skeleton written by tools/generators/regression from the @card:SCR-003 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-003 Set up screening steps', () => {
    test.fixme(
        'An admin saves a plan with an interview and two references @card:SCR-003',
        { tag: '@api' },
        async () => {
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
        }
    );

    test.fixme('A plan needs at least one step @card:SCR-003', { tag: '@api' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @negative
        // Given an admin has the Console open on New Plan
        // When the admin names the plan "Empty Plan", adds no steps, and presses the blue button on the Steps step
        // Then the Steps step shows the message for "PW_Error_Scr_Plan_Has_No_Steps"
        // And the wizard stays on the Steps step
        // And no Screening Plan is saved
    });

    test.fixme('Roles using the plan show it @card:SCR-003', { tag: '@api' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @op:Screening.listPlans @op:Screening.getBoard
        // Given an admin has the Console open on New Plan
        // And a program "Youth Mentoring" with roles "Mentor" and "Tutor"
        // When the admin saves the plan "Mentor Screening" with an Interview step for the role "Mentor"
        // Then the role "Mentor" shows "Mentor Screening" as its screening plan
        // And the role "Tutor" shows no screening plan
        // And the board for "Mentor Screening" opens with an "Interview" column
    });

    test.fixme('The plan wizard reaches Save with the blue button alone @card:SCR-003', { tag: '@api' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan
        // Given an admin has the Console open on New Plan
        // When the admin gives only the required answers and presses only the blue button
        // Then the wizard reaches the review step and Save calls Screening.savePlan once
    });

    test.fixme('A plan with no name says what to fix @card:SCR-003', { tag: '@api' }, async () => {
        // Tags: @card:SCR-003 @api @ui @op:Screening.savePlan @negative
        // Given an admin has the Console open on New Plan
        // When the admin leaves the name blank, adds an Interview step, and clicks Save on the review step
        // Then the step shows the message for "PW_Error_Validation"
        // And no Screening Plan is saved
    });
});
