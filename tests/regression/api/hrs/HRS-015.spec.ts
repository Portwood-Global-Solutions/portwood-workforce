// Regression script for HRS-015 (API, through the Apex REST resources): Hours rules: one place for Hours Status and the daily limit.
// Skeleton written by tools/generators/regression from the @card:HRS-015 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-015 Hours rules: one place for Hours Status and the daily limit', () => {
    test.fixme(
        'Hours logged past the daily limit count the shifts already on that day @card:HRS-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-015 @api @op:Hours.logHours @negative
            // Given a volunteer "Ana Ruiz" with a Completed Assignment of 8 hours yesterday
            // And a coordinator with the PW_Coordinator permission set group
            // And Portwood Settings has Most Hours in a Day 12, the default
            // When the coordinator logs 5 hours for Ana on yesterday's date
            // Then the call is refused with "PW_Error_Hrs_Hours_Too_High"
            // And no Time Entry is created
            // And logging 4 hours for Ana on yesterday's date works
        }
    );

    test.fixme(
        "A shift lead's check-out past the daily limit is kept, capped, and left for approval @card:HRS-015",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-015 @api @op:Hours.applyLedRosterActions @lead
            // Given Portwood Settings has Most Hours in a Day 12, the default
            // And the program "Food Rescue" has Who Approves Hours "Automatic"
            // And "Ana Ruiz" already has a Completed Assignment with 10 hours today
            // And Ana is Checked In on a "Food Rescue" Shift "Evening Sort" today whose Lead Volunteer is "Lee Grant", with Check-In Time 4 hours ago
            // And Lee is signed in with lead tools
            // When Lee sends a CheckOut action for Ana's Assignment
            // Then the action is done and Ana's Assignment has Status "Completed"
            // And Ana's Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve
        }
    );
});
