// Regression script for MSG-002 (API, through the Apex REST resources): Messaging service: inbox.
// Skeleton written by tools/generators/regression from the @card:MSG-002 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-002 Messaging service: inbox', () => {
    test.fixme('Conversations for the Messages screen @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listThreads
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" sent an Inbound Message "Can I bring my son?" 1 hour ago that nobody has read
        // And "Ben Ortiz" sent an Inbound Message "Thanks!" 2 days ago that "Casey Coordinator" has read
        // When "Casey Coordinator" calls Messaging.listThreads with:
        //   """json
        //   { "query": { "unreadOnly": false, "limitCount": 50 } }
        //   """
        // Then the call returns 2 ThreadViews, "Ava Reed" first with unread 1, then "Ben Ortiz" with unread 0
    });

    test.fixme('List threads shows only unread conversations when asked @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listThreads
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has an unread Inbound Message and "Ben Ortiz" has only read Messages
        // When "Casey Coordinator" calls Messaging.listThreads with unreadOnly true and limitCount 50
        // Then the call returns only the thread for "Ava Reed"
    });

    test.fixme('List threads is refused for a bad limit @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listThreads @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Messaging.listThreads with unreadOnly false and limitCount 0
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('List threads runs in user mode @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listThreads @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And "Ava Reed" has an unread Inbound Message
        // When "Una Unlisted" calls Messaging.listThreads with unreadOnly false and limitCount 50
        // Then the call returns no threads or is refused
    });

    test.fixme('List threads with 200 conversations stays in budget @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listThreads @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 200 volunteers who each sent an Inbound Message
        // When "Casey Coordinator" calls Messaging.listThreads with unreadOnly false and limitCount 200
        // Then the call returns 200 ThreadViews
        // And the call uses at most 3 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'A coordinator answers a volunteer; the reply is logged on the thread @card:MSG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-002 @api @op:Messaging.replyToVolunteer
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" sent an Inbound Message "Can I bring my son?" with Thread Key "T-1"
            // When "Casey Coordinator" calls Messaging.replyToVolunteer with:
            //   """json
            //   { "reply": { "contactId": "{Contact Ava Reed}", "inReplyToId": "{Message Can I bring my son?}", "bodyText": "Yes, if he is 12 or older." } }
            //   """
            // Then the call returns a MessageView with direction "Outbound" for "Ava Reed"
            // And an Outbound Message with Thread Key "T-1", Sent By "Casey Coordinator", and Body "Yes, if he is 12 or older." is logged for "Ava Reed"
        }
    );

    test.fixme(
        "Reply to volunteer is refused: Salesforce's daily email limit is reached. The rest will send tomorrow @card:MSG-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-002 @api @op:Messaging.replyToVolunteer @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Salesforce's daily single-email limit for the org is used up
            // And "Ava Reed" sent an Inbound Message "Can I bring my son?"
            // When "Casey Coordinator" calls Messaging.replyToVolunteer for "Ava Reed" with bodyText "Yes."
            // Then the call is refused with "PW_Error_Msg_Daily_Limit"
        }
    );

    test.fixme('Reply to volunteer is refused for an empty reply @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.replyToVolunteer @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Messaging.replyToVolunteer for "Ava Reed" with a blank bodyText
        // Then the call is refused with "PW_Error_Validation"
        // And no Message is logged
    });

    test.fixme("The signed-in volunteer's conversation with the org @card:MSG-002", { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.listMyMessages @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" sent an Inbound Message "Can I bring my son?" and "Casey Coordinator" answered "Yes."
        // And "Ben Ortiz" has his own Messages with the org
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/listMyMessages
        // Then the answer is HTTP 200 with 2 MessageViews, both for "Ava Reed"
        // And no Message for "Ben Ortiz" is in the answer
    });

    test.fixme('The signed-in volunteer writes to the org from the portal @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with:
        //   """json
        //   { "bodyText": "I will be 10 minutes late." }
        //   """
        // Then the answer is HTTP 200 with a MessageView whose direction is "Inbound"
        // And an Inbound Message with Channel "Portal", Status "Received", and Body "I will be 10 minutes late." is logged for "Ava Reed"
    });

    test.fixme("A volunteer cannot reply on another person's thread @card:MSG-002", { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ben Ortiz" has a Message "Private note to Ben"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with bodyText "Hi" and inReplyToId the Id of "Private note to Ben"
        // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
        // And no Message is logged
    });

    test.fixme('Reply as volunteer is refused for an empty message @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with a blank bodyText
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
    });

    test.fixme('Reply as volunteer is rate limited @card:MSG-002', { tag: '@api' }, async () => {
        // Tags: @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // And "Ava Reed" already sent messages up to the limit from one IP address in this window
        // When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with bodyText "One more"
        // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
        // And no Message is logged
    });

    test.fixme(
        'Messaging inbox refuses a missing, expired, or forged session @card:MSG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-002 @api @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed"
            // And these cases, each tried on its own:
            //   | operation        | session                                                                   |
            //   | listMyMessages   | no session                                                                |
            //   | listMyMessages   | a blank session                                                           |
            //   | listMyMessages   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | listMyMessages   | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | listMyMessages   | a forged session key that matches no Portal Session                       |
            //   | replyAsVolunteer | no session                                                                |
            //   | replyAsVolunteer | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | replyAsVolunteer | a forged session key that matches no Portal Session                       |
            //   | replyAsVolunteer | a portal session with Sign-In Type "Kiosk" (no self scope)                |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/messaging/the case's operation with that session
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Messaging service
        }
    );
});
