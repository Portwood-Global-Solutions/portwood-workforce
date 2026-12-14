// Regression script for MSG-011 (API, through the Apex REST resources): Messaging service: one-click links in reminders.
// Skeleton written by tools/generators/regression from the @card:MSG-011 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-011 Messaging service: one-click links in reminders', () => {
    test.fixme(
        'A shift reminder carries one-click Confirm and Cancel links @card:MSG-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-011 @api @op:Messaging.sendReminders @system
            // Given a Confirmed Assignment for "Ana Ruiz" on a Shift "Saturday Sort" whose reminder time has come
            // When the reminder job runs
            // Then Ana gets a PW_Shift_Reminder email with a confirmLink and a cancelLink
            // And her reminder's Message has a Link Digest and Link Expires On the shift's start
            // And the Message body shows "(hidden for security)" in place of both links
        }
    );

    test.fixme(
        'A one-click Cancel from a reminder hands the spot to the waitlist @card:MSG-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-011 @api @op:Messaging.applyOneClick @op:Assignment.cancelAssignments @public
            // Given Ana's reminder for the full Shift "Saturday Sort" and "Ben Cole" first on its waitlist
            // When someone opens the reminder's cancelLink
            // Then Ana's Assignment has Status "Cancelled" and she gets the usual cancel notice
            // And Ben's Assignment becomes "Confirmed" through Waitlist.promoteNext
            // And opening the same link again answers "PW_Error_Msg_Link_Used"
        }
    );

    test.fixme('A forged or expired one-click Cancel key cancels nothing @card:MSG-011', { tag: '@api' }, async () => {
        // Tags: @card:MSG-011 @api @op:Messaging.applyOneClick @public @negative @security
        // Given Ana's reminder for the Shift "Saturday Sort", whose cancelLink has expired, and "Ben Cole" first on its waitlist
        // When someone posts the expired key, then a forged key one character different from a live one, to portwood/v1/messaging/applyOneClick with no session
        // Then both answers are HTTP 400 with label key "PW_Error_Msg_Link_Used"
        // And Ana's Assignment is still "Confirmed", Ben is still on the waitlist, and no cancel notice is queued
        // And PW_AssignmentSystem.cancelAsSystem was never called
    });
});
