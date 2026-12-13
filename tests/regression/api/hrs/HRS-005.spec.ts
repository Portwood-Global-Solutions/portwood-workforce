// Regression script for HRS-005 (API, through the Apex REST resources): Approve hours.
// Skeleton written by tools/generators/regression from the @card:HRS-005 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-005 Approve hours', () => {
    test.fixme('A coordinator approves ten entries at once @card:HRS-005', { tag: '@api' }, async () => {
        // Tags: @card:HRS-005 @api @ui @op:Hours.listHoursForApproval @op:Hours.decideHours
        // Given 10 Pending Time Entries in the Program "Food Pantry" from the last 7 days
        // And a coordinator opens Approve Hours in the Console
        // When the coordinator filters by Food Pantry, checks all ten lines, and clicks Approve
        // Then the screen says 10 approved
        // And all 10 Time Entries have Status "Approved"
        // And the list no longer shows them
    });

    test.fixme('A rejected entry needs a reason @card:HRS-005', { tag: '@api' }, async () => {
        // Tags: @card:HRS-005 @api @ui @op:Hours.decideHours @negative
        // Given a Pending Time Entry for "Ben Cole"
        // And a coordinator has Approve Hours open
        // When the coordinator checks Ben's line and clicks Reject without typing a reason
        // Then the step asks for a short reason in plain words and does not send the decision
        // And Ben's Time Entry still has Status "Pending"
    });

    test.fixme('Approved hours show on the volunteer totals @card:HRS-005', { tag: '@api' }, async () => {
        // Tags: @card:HRS-005 @api @ui @op:Hours.decideHours @op:Hours.getHoursTotals
        // Given "Ana Ruiz" has 10.00 Lifetime Hours and a Pending Time Entry for 2.00 hours
        // And a coordinator has Approve Hours open
        // When the coordinator approves Ana's 2.00 hours
        // Then Ana's Lifetime Hours is 12.00
        // And Ana's totals show 12.00 lifetime hours
    });
});
