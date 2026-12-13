// Regression script for ASG-011 (API, through the Apex REST resources): Sign up your group for a shift.
// Skeleton written by tools/generators/regression from the @card:ASG-011 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-011 Sign up your group for a shift', () => {
    test.fixme(
        'A group leader signs up members of their group for an open shift @card:ASG-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-011 @api @ui @op:Groups.getMyGroup @op:Assignment.claimShiftForMembers @guest
            // Given "Gia Lopez" leads the Group "Lopez Family" with members "Ana Lopez" and "Ben Lopez", all Active with a Valid waiver
            // And "Gia Lopez" is signed in to the portal
            // And an open public Shift "Saturday Food Sort" tomorrow with 5 Open Spots
            // When Gia opens Sign Up My Group, ticks "Ana Lopez" and "Ben Lopez", and presses Sign up on "Saturday Food Sort"
            // Then "Ana Lopez" and "Ben Lopez" each have an Assignment on the shift with Status "Confirmed" and Source "Portal"
            // And the page says 2 members are signed up and shows the shift time and place
        }
    );
});
