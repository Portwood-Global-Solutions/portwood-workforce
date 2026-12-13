// Regression script for MSG-004 (API, through the Apex REST resources): Send a message to volunteers.
// Skeleton written by tools/generators/regression from the @card:MSG-004 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-004 Send a message to volunteers', () => {
    test.fixme(
        'A coordinator sends an email to everyone on Saturday shifts @card:MSG-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Shifts "Saturday Sort" and "Saturday Pack" next Saturday with 12 Confirmed Assignments between them, each person with an email address
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/send-message", picks the people on Saturday shifts, writes the subject "Parking has moved" and a message, and clicks the blue Send button on the review step
            // Then the screen says 12 messages will go out in 5 minutes and shows a red Stop sending button
            // And a Bulk Send "Parking has moved" with Status "Scheduled" and Recipients 12 is saved
        }
    );

    test.fixme('People who opted out are counted but not sent to @card:MSG-004', { tag: '@api' }, async () => {
        // Tags: @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Shift "Saturday Sort" has Confirmed Assignments for 5 people, and 2 of them have Email Opt Out checked
        // When "Casey Coordinator" picks Shift "Saturday Sort" as the audience in the wizard at "#/send-message" and goes on to the review step
        // Then the review step says 3 people will get it and 2 opted out
        // And after sending, Messages are logged for the 3 people only
    });

    test.fixme('A scheduled send can be stopped @card:MSG-004', { tag: '@api' }, async () => {
        // Tags: @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Casey Coordinator" sent "Parking has moved" through the wizard 1 minute ago
        // When "Casey Coordinator" clicks the red Stop sending button for "Parking has moved"
        // Then the screen says the send was stopped and it leaves the list of held sends
        // And Bulk Send "Parking has moved" has Status "Stopped"
    });
});
