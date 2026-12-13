// Regression script for MSG-007 (API, through the Apex REST resources): Messaging service: bulk messages and reminders.
// Skeleton written by tools/generators/regression from the @card:MSG-007 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-007 Messaging service: bulk messages and reminders', () => {
    test.fixme(
        'Count who a message would reach, and who is skipped for opt-out or no email @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.previewAudience
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Shift "Saturday Sort" has Confirmed Assignments for these volunteers:
            //   | name       | Email            | Email Opt Out (HasOptedOutOfEmail) |
            //   | Ava Reed   | ava@example.org  | false                              |
            //   | Ben Ortiz  | ben@example.org  | false                              |
            //   | Cy Lane    | cy@example.org   | true                               |
            //   | Ned Nomail |                  | false                              |
            // When "Casey Coordinator" calls Messaging.previewAudience with:
            //   """json
            //   { "query": { "kind": "Shift", "recordId": "{Shift Saturday Sort}", "contactIds": [] } }
            //   """
            // Then the call succeeds and returns an AudiencePreview with count 2, optedOut 1, and noEmail 1
            // And sampleNames holds "Ava Reed" and "Ben Ortiz"
            // And no Message was logged
        }
    );

    test.fixme(
        'Preview audience is refused when the audience has no record @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.previewAudience @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Messaging.previewAudience with kind "Shift" and no recordId
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('Preview audience runs in user mode @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.previewAudience @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And Shift "Saturday Sort" has 3 Confirmed Assignments
        // When "Una Unlisted" calls Messaging.previewAudience for Shift "Saturday Sort"
        // Then the call returns count 0 or is refused
    });

    test.fixme(
        'Queue a bulk message, held five minutes so it can be stopped @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.sendMessage
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And the Portwood Settings Bulk Send Wait (Minutes) is 5
            // And Shift "Saturday Sort" has Confirmed Assignments for "Ava Reed", "Ben Ortiz", "Cy Lane", and "Dee Diaz"
            // And "Cy Lane" has Email Opt Out checked, "Dee Diaz" has Preferred Channel "Portal Only", and "Ava Reed" has News Email Opt-In unchecked
            // When "Casey Coordinator" calls Messaging.sendMessage with:
            //   """json
            //   {
            //     "draft": {
            //       "audience": { "kind": "Shift", "recordId": "{Shift Saturday Sort}", "contactIds": [] },
            //       "subject": "Parking has moved",
            //       "bodyHtml": "<p>Please park behind the warehouse.</p>"
            //     }
            //   }
            //   """
            // Then the call succeeds and returns a SendResult with queued 2, skippedOptOut 2, and stopUntil 5 minutes from now
            // And one Bulk Send (PW_Broadcast__c) is saved with:
            //   | field                          | value               |
            //   | Subject (PW_Subject__c)        | Parking has moved   |
            //   | Kind (PW_Kind__c)              | Operational         |
            //   | Status (PW_Status__c)          | Scheduled           |
            //   | Send At (PW_Send_At__c)        | 5 minutes from now  |
            //   | Recipients (PW_Recipient_Count__c) | 2               |
            //   | Shift (PW_Shift__c)            | Saturday Sort       |
            // And a Message with Status "Queued" and Bulk Send set to it is logged for "Ava Reed" and "Ben Ortiz"
            // And no email has been handed to Salesforce yet
        }
    );

    test.fixme(
        'Send message is refused: Nobody in that group can get email right now @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.sendMessage @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Shift "Saturday Sort" has Confirmed Assignments only for "Cy Lane", who has Email Opt Out checked, and "Ned Nomail", who has no email
            // When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with subject "Hello" and a body
            // Then the call is refused with "PW_Error_Msg_No_Recipients"
            // And no Bulk Send is saved
        }
    );

    test.fixme('Send message is refused: Add a subject and a message @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.sendMessage @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Shift "Saturday Sort" has a Confirmed Assignment for "Ava Reed"
        // And these cases, each tried on its own:
        //   | subject | body          |
        //   |         | <p>Hello</p>  |
        //   | Hello   |               |
        //   |         |               |
        // When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with subject the case's subject and bodyHtml the case's body
        // Then the call is refused with "PW_Error_Msg_Empty_Message"
        // And no Bulk Send is saved
    });

    test.fixme('Send message is refused for a send time in the past @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.sendMessage @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Shift "Saturday Sort" has a Confirmed Assignment for "Ava Reed"
        // When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with sendAt yesterday
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme(
        'A News bulk send goes only to people who opted in to news email @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.sendMessage
            // Given the default Portwood Settings
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And volunteers "Ava Reed" with News Email Opt-In checked, "Ben Ortiz" with it unchecked, and "Dee Diaz" with it checked and Preferred Channel "Portal Only", none with a shift in 90 days
            // When "Casey Coordinator" calls Messaging.sendMessage to the NoShiftInDays audience with days 90, subject "We miss you", a body, and no kind
            // Then the call succeeds and returns a SendResult with queued 1 and skippedOptOut 2
            // And the Bulk Send has Kind "News", and only "Ava Reed" has a Queued Message
            // And the same send with kind "News" to Shift "Saturday Sort" also skips everyone without News Email Opt-In
        }
    );

    test.fixme(
        'Operational is only for a roster, and the Tag audience waits for tags @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.sendMessage @negative
            // Given the default Portwood Settings
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with no shift in 90 days
            // And these cases, each tried on its own:
            //   | audience kind  | kind        |
            //   | NoShiftInDays  | Operational |
            //   | Contacts       | Operational |
            //   | Tag            |             |
            // When "Casey Coordinator" calls Messaging.sendMessage with the case's audience kind and kind, a subject, and a body
            // Then the call is refused with "PW_Error_Validation"
            // And no Bulk Send is saved
        }
    );

    test.fixme(
        'Stop a held bulk send (the red Stop sending button on Home) @card:MSG-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-007 @api @op:Messaging.stopSend
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Casey Coordinator" queued a Bulk Send "Parking has moved" to 2 people 1 minute ago
            // When "Casey Coordinator" calls Messaging.stopSend with:
            //   """json
            //   { "batchId": "{Bulk Send Parking has moved}" }
            //   """
            // Then the call returns 2
            // And Bulk Send "Parking has moved" has Status "Stopped"
            // And both of its Messages have Status "Stopped"
            // And no email is sent when the held sends are released later
        }
    );

    test.fixme('Stop send is refused when the messages already went out @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.stopSend @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Bulk Send "Parking has moved" with Status "Sent" whose Messages have Status "Sent"
        // When "Casey Coordinator" calls Messaging.stopSend for Bulk Send "Parking has moved"
        // Then the call is refused with "PW_Error_Msg_Too_Late_To_Stop"
    });

    test.fixme('Stop send is refused for a send that does not exist @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.stopSend @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Messaging.stopSend with the Id of a deleted Bulk Send
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme('Held bulk sends that can still be stopped @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.listPendingSends
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Bulk Send "Parking has moved" queued 1 minute ago to 2 people by "Casey Coordinator"
        // And a Bulk Send "Old news" with Status "Sent"
        // And a Bulk Send "Never mind" with Status "Stopped"
        // When "Casey Coordinator" calls Messaging.listPendingSends
        // Then the call returns one PendingSend with subject "Parking has moved", recipients 2, createdByName "Casey Coordinator", sendsAt 4 minutes from now, and kind "Operational"
    });

    test.fixme('Send shift and event reminders whose lead time has come @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.sendReminders @system
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And the Portwood Settings First Reminder (Hours Before) is 24 and Second Reminder (Hours Before) is 2
        // And a Shift "Tomorrow Sort" for Role "Sorter" that starts 23 hours from now
        // And "Ava Reed" has a Confirmed Assignment on "Tomorrow Sort" with Shift Reminders checked
        // And "Ben Ortiz" has a Confirmed Assignment on "Tomorrow Sort" with Shift Reminders unchecked
        // And "Cy Lane" has a Cancelled Assignment on "Tomorrow Sort"
        // When the system calls Messaging.sendReminders with asOf now
        // Then the call returns 1
        // And a reminder Message with template PW_Shift_Reminder and Related Record ID set to "Ava Reed"'s Assignment is logged for "Ava Reed"
        // And "Ava Reed"'s Assignment has Reminders Sent (PW_Reminders_Sent__c) 1
        // And no reminder Message is logged for "Ben Ortiz" or "Cy Lane"
    });

    test.fixme('Each reminder is sent only once per lead time @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.sendReminders @system
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And the Portwood Settings First Reminder (Hours Before) is 24 and Second Reminder (Hours Before) is 2
        // And "Ava Reed" has a Confirmed Assignment on a Shift that starts 23 hours from now
        // And the system already called Messaging.sendReminders with asOf now
        // When the system calls Messaging.sendReminders again with asOf 30 minutes later
        // Then the call returns 0
        // And "Ava Reed" has exactly one reminder Message for that Assignment
    });

    test.fixme('The reminder job handles 200 assignments in one batch @card:MSG-007', { tag: '@api' }, async () => {
        // Tags: @card:MSG-007 @api @op:Messaging.sendReminders @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 200 Confirmed Assignments on Shifts that start 23 hours from now, each person with Shift Reminders checked
        // When PW_ReminderJob runs one batch of 200
        // Then the batch stays within 5 SOQL queries, 2 DML statements, and 8000 ms of CPU
        // And 200 reminder Messages are logged
    });
});
