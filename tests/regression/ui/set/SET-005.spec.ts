// Regression script for SET-005 (UI, through the screens): Change Portwood settings.
// Skeleton written by tools/generators/regression from the @card:SET-005 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-005 Change Portwood settings', () => {
    test.fixme('An admin turns Events on and the Events menu appears @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.getSettings @op:Setup.setFeatures
        // Given Portwood Settings has Events On false
        // And an admin has the Console open on Settings
        //   """
        //   {{org}}/lightning/n/PW_Console#/settings
        //   """
        // And the Console menu has no Events item
        // When the admin turns on Events on the Features step and saves on the review step
        // Then the review step read back "Events: on" before Save
        // And when the background deployment finishes, Portwood Settings has Events On true
        // And after a reload the Console menu shows Events
    });

    test.fixme('An admin copies the embed snippet for their website @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.buildEmbedSnippet
        // Given the portal site "PW_Volunteer_Portal" exists
        // And an admin has the Console open on Settings
        // When the admin opens Website sign-up, picks the frame snippet, and clicks Copy
        // Then the clipboard holds the snippet from buildEmbedSnippet
        // And the screen says the snippet was copied
        // And the screen tells the admin to allow their website's address in the site's clickjack and CORS settings
    });

    test.fixme('A setting change is saved and shown on the review step @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.getSettings @op:Setup.saveSettings
        // Given Portwood Settings has Who Approves Hours "Automatic"
        // And an admin has the Console open on Settings
        // When the admin picks Coordinator on the Hours step, presses the blue button to the review step, and clicks Save
        // Then the review step read back "Coordinator approves hours" before Save
        // And saveSettings is called with hoursApprovalMode "Coordinator"
        // And when the background deployment finishes, Portwood Settings has Who Approves Hours "Coordinator"
        // And the screen says the change is saving and then that it is saved
    });

    test.fixme('Settings reaches Save with only the blue button @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.saveSettings
        // Given an admin has the Console open on Settings
        // When the admin presses only the blue button on every step, changing nothing
        // Then the wizard reaches the review step and Save
        // And Save calls saveSettings
        // And Back on every step is a plain link
    });

    test.fixme('Stop keeps unsaved settings as a draft @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.saveWizardDraft
        // Given an admin has the Console open on Settings
        // And the admin changed Small Group Size to 10 and moved on to the next step
        // When the admin presses the red Stop button
        // Then a Wizard Draft for the settings wizard is saved through Setup.saveWizardDraft with Small Group Size 10 in its answers
        // And no settings deployment starts
        // And opening it from Home reopens Settings on the same step with 10 filled in
    });

    test.fixme('A value that does not fit is caught on the step @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.saveSettings @negative
        // Given an admin has the Console open on Settings
        // When the admin types "lots" for Small Group Size and saves
        // Then the step shows the message for "PW_Error_Set_Bad_Value"
        // And Portwood Settings keeps its old Small Group Size
    });

    test.fixme('The embed snippet before the portal exists says what to do @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.buildEmbedSnippet @negative
        // Given the portal site "PW_Volunteer_Portal" does not exist
        // And an admin has the Console open on Settings
        // When the admin opens Website sign-up
        // Then the step shows the message for "PW_Error_Set_Site_Missing"
        // And no Copy button is shown
    });

    test.fixme('A coordinator cannot change settings @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @api @ui @op:Setup.getSettings @negative @security
        // Given a coordinator has the Console open on Settings
        // When the coordinator turns on Events and saves
        // Then the step shows the message for "PW_Error_Set_Not_Admin"
        // And Portwood Settings is unchanged
    });

    test.fixme('Settings works with the keyboard alone @card:SET-005', { tag: '@ui' }, async () => {
        // Tags: @card:SET-005 @ui @a11y
        // Given an admin has the Console open on Settings
        // When the admin turns a feature on and saves using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And every switch says on or off in words, not only by color
        // And axe finds no WCAG 2.1 AA violations on any step
    });
});
