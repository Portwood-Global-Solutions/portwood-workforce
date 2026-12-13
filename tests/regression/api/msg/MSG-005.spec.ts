// Regression script for MSG-005 (API, through the Apex REST resources): Answer volunteer replies.
// Skeleton written by tools/generators/regression from the @card:MSG-005 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-005 Answer volunteer replies', () => {
    test.fixme(
        'A coordinator answers a reply and the thread is marked read @card:MSG-005',
        { tag: '@api' },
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

    test.fixme('A reply to an opted-out person is still allowed @card:MSG-005', { tag: '@api' }, async () => {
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
});
