// Regression script for MSG-005 (UI, through the screens): Answer volunteer replies.
// Skeleton written by tools/generators/regression from the @card:MSG-005 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-005 Answer volunteer replies', () => {
    test.fixme(
        'A coordinator answers a reply and the thread is marked read @card:MSG-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MSG-005 @api @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" sent an Inbound Message "Can I bring my son?" that nobody has read
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/inbox", opens the thread with "Ava Reed", types "Yes, if he is 12 or older.", and clicks the blue Send button
            // Then the reply shows at the bottom of the thread and the thread no longer shows as unread
            // And the Inbound Message has Status "Read" and a Read At
            // And an Outbound Message to "Ava Reed" with Body "Yes, if he is 12 or older." is logged
        }
    );

    test.fixme('A reply to an opted-out person is still allowed @card:MSG-005', { tag: '@ui' }, async () => {
        // Tags: @card:MSG-005 @api @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Cy Lane" has Email Opt Out checked and sent an Inbound Message "Please call me"
        // When "Casey Coordinator" replies "I will call you today." to "Cy Lane" at "#/inbox"
        // Then the reply is sent and an Outbound Message to "Cy Lane" is logged
    });

    test.fixme('Threads show the newest first @card:MSG-005', { tag: '@ui' }, async () => {
        // Tags: @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ben Ortiz" wrote 2 days ago, "Ava Reed" wrote 1 hour ago, and "Cy Lane" wrote yesterday
        // When "Casey Coordinator" opens the Console at "#/inbox"
        // Then the threads are listed as "Ava Reed", "Cy Lane", "Ben Ortiz"
    });

    test.fixme('The inbox shows refusals in plain words @card:MSG-005', { tag: '@ui' }, async () => {
        // Tags: @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | operation        | labelKey                 | message                                                                  |
        //   | listThreads      | PW_Error_Validation      | Something needs a fix. Check the answers marked in red.                  |
        //   | replyToVolunteer | PW_Error_Msg_Daily_Limit | Salesforce's daily email limit is reached. The rest will send tomorrow. |
        // And Messaging.the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" uses the inbox at "#/inbox" until it calls the case's operation
        // Then the screen shows the case's message
    });

    test.fixme('The inbox stays usable with 200 threads @card:MSG-005', { tag: '@ui' }, async () => {
        // Tags: @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @bulk @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And listThreads returns 200 ThreadViews
        // When "Casey Coordinator" opens the Console at "#/inbox"
        // Then the list is paged, newest first, and every thread is reachable by keyboard
    });

    test.fixme('The inbox works by keyboard only @card:MSG-005', { tag: '@ui' }, async () => {
        // Tags: @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" opens the Console at "#/inbox" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
