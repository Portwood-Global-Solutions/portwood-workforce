// Regression script for SET-004 (UI, through the screens): Set up Portwood.
// Skeleton written by tools/generators/regression from the @card:SET-004 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-004 Set up Portwood', () => {
    test.fixme('An admin finishes setup with only the required answers @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.getSetupStatus @op:Setup.saveOrgProfile @op:Setup.assignPermissions @op:Setup.verifySetupStep
        // Given an admin has the Console open on Set up Portwood
        //   """
        //   {{org}}/lightning/n/PW_Console#/setup
        //   """
        // And staff users "Cara Diaz" and "Dev Shah"
        // When the admin types "Riverside Food Bank", keeps the suggested time zone, keeps Magic link for sign-in, picks Cara as a coordinator and Dev as a shift lead, and presses only the blue button through to Finish
        // Then the review step read back the organization, the sign-in mode, and the two people before Finish
        // And Portwood Settings gets Organization Name "Riverside Food Bank" and Sign-In Mode "Small"
        // And Cara has the "PW_Coordinator" group and Dev has the "PW_Shift_Lead" group
        // And the wizard shows what to do next as blue buttons
        // And no Wizard Draft is left for Set up Portwood
    });

    test.fixme('Stop saves a draft and the wizard opens where it stopped @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
        // Given an admin has the Console open on Set up Portwood
        // And the admin typed "Riverside Food Bank" and moved on to the Sign-in step
        // When the admin presses the red Stop button
        // Then a Wizard Draft for "setup-wizard" is saved on the Sign-in step with "Riverside Food Bank" in its answers
        // And Home lists "Finish setting up Portwood"
        // And opening it from Home reopens the wizard on the Sign-in step with "Riverside Food Bank" filled in
        // And Back on that step is a plain link to the Your organization step
    });

    test.fixme(
        'An admin adds a first program and a first waiver in Set up Portwood @card:SET-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SET-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
            // Given an admin has the Console open on Set up Portwood at the First program step
            // When the admin names the program "Food Rescue" with one role "Food Sort", goes on, types the waiver text for "General Waiver", picks "Food Rescue", and presses only the blue button through to Finish
            // Then a Program "Food Rescue" with Status "Active" and a Role "Food Sort" exist
            // And an Active Waiver Template "General Waiver" is required for "Food Sort"
            // And Where Set up Portwood stands shows the FirstProgram and FirstWaiver steps as done
        }
    );

    test.fixme('The Your team step lists the active staff to choose from @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.listStaffUsers @op:Setup.assignPermissions
        // Given an admin has the Console open on Set up Portwood at the Your team step
        // And active staff users "Cara Diaz" with the "PW_Coordinator" group and "Dev Shah" with none
        // When the step opens
        // Then it lists "Cara Diaz" (shown as a coordinator already) and "Dev Shah", by name, from Setup.listStaffUsers
        // And choosing "Dev Shah" as a shift lead and pressing the blue button gives Dev the "PW_Shift_Lead" group
    });

    test.fixme('A failed step check says what to fix @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.verifySetupStep
        // Given an admin has the Console open on Set up Portwood at the Portal step
        // And the portal site "PW_Volunteer_Portal" does not exist
        // When the admin clicks Check it worked
        // Then the step says in plain words that Digital Experiences is not turned on yet
        // And it offers the link that opens that Setup page in a new tab
        // And the Portal step is still not done
    });

    test.fixme('A blank organization name is caught on the step @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.saveOrgProfile @negative
        // Given an admin has the Console open on Set up Portwood
        // When the admin leaves the organization name empty and presses the blue button
        // Then the step shows the message for "PW_Error_Validation" next to the name
        // And the wizard stays on the Your organization step
    });

    test.fixme(
        'A coordinator opening Set up Portwood is told only an admin can @card:SET-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SET-004 @api @ui @op:Setup.getSetupStatus @negative @security
            // Given a coordinator has the Console open on Set up Portwood
            // When the screen loads
            // Then the screen shows the message for "PW_Error_Set_Not_Admin"
            // And no setup step can be changed
        }
    );

    test.fixme('Resuming a draft someone threw away says so @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @api @ui @op:Setup.discardWizardDraft @negative
        // Given an admin has Home open with the draft "Finish setting up Portwood"
        // And another admin throws that draft away
        // When the first admin opens the draft and presses Stop again
        // Then the step shows the message for "PW_Error_Set_Draft_Gone"
    });

    test.fixme('Picking staff from 200 users stays usable @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @ui @op:Setup.assignPermissions @bulk
        // Given an admin has the Console open on Set up Portwood at the Your team step
        // And 200 staff users
        // When the admin opens the people picker
        // Then the list shows users a page at a time, sorted by name
        // And the admin can reach every page and pick any user with the keyboard alone
    });

    test.fixme('Set up Portwood works with the keyboard alone @card:SET-004', { tag: '@ui' }, async () => {
        // Tags: @card:SET-004 @ui @a11y
        // Given an admin has the Console open on Set up Portwood
        // When the admin goes through every step using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And every button has words and an icon
        // And axe finds no WCAG 2.1 AA violations on any step
    });
});
