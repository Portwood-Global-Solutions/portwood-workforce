// Regression script for MSG-006 (API, through the Apex REST resources): Read messages and choose how we reach you.
// Skeleton written by tools/generators/regression from the @card:MSG-006 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-006 Read messages and choose how we reach you', () => {
    test.fixme('A volunteer replies to a coordinator @card:MSG-006', { tag: '@api' }, async () => {
        // Tags: @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Casey Coordinator" sent "Ava Reed" the message "Can you lead next week?"
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/my-messages", types "Yes, I can." under the coordinator's message, and clicks the blue Send button
        // Then the reply shows in the conversation
        // And an Inbound Message from "Ava Reed" with Body "Yes, I can." is logged and shows as unread on the Console inbox
    });

    test.fixme('A volunteer chooses to read news in the portal only @card:MSG-006', { tag: '@api' }, async () => {
        // Tags: @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has News Email Opt-In checked
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the preferences on "#/my-messages", chooses to hear from the org in the portal only, and clicks the blue Save button
        // Then the page offers no text message setting, because Portwood sends no texts
        // And the saved preferences have preferredChannel "Portal Only" and Contact "Ava Reed" has Preferred Channel (PW_Preferred_Channel__c) "Portal Only"
    });

    test.fixme('A one-click Unsubscribe link works once @card:MSG-006', { tag: '@api' }, async () => {
        // Tags: @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has News Email Opt-In checked and got a news email with a one-click Unsubscribe link
        // When "Ava Reed" opens the Unsubscribe link in the portal with no session, and then opens it again
        // Then the first visit says she will get no more of these emails and Contact "Ava Reed" has News Email Opt-In unchecked
        // And the second visit shows "This link was already used or has expired."
    });
});
