// Regression script for ASG-011 (UI, through the screens): Sign up your group for a shift.
// Skeleton written by tools/generators/regression from the @card:ASG-011 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-011 Sign up your group for a shift', () => {
    test.fixme(
        'A group leader signs up members of their group for an open shift @card:ASG-011',
        { tag: '@ui' },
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

    test.fixme(
        'A volunteer who leads no group is sent to Sign Up for Shifts @card:ASG-011',
        { tag: '@ui' },
        async () => {
            // Tags: @card:ASG-011 @ui @op:Groups.getMyGroup @guest
            // Given an Active volunteer "Ana Ruiz" who leads no group, signed in to the portal
            // When Ana opens Sign Up My Group
            // Then the page sends her to Sign Up for Shifts
            // And the menu shows no Sign Up My Group entry for her
        }
    );

    test.fixme("Group sign-up shows a member's problem on the page @card:ASG-011", { tag: '@ui' }, async () => {
        // Tags: @card:ASG-011 @ui @op:Assignment.claimShiftForMembers @guest @negative
        // Given "Gia Lopez" is signed in and has Sign Up My Group open
        // And the claimShiftForMembers call fails for "Ben Lopez" with "PW_Error_Asg_Not_Eligible"
        // When Gia presses Sign up on a shift for "Ana Lopez" and "Ben Lopez"
        // Then the page shows the message for "PW_Error_Asg_Not_Eligible" in plain words next to "Ben Lopez"
        // And the page shows the same way for "PW_Error_Asg_Not_Your_Member" and "PW_Error_Not_Found"
    });

    test.fixme('Group sign-up with no session goes to Sign in @card:ASG-011', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-011 @ui @guest @security
        // Given no portal session is stored in the browser
        // When a person opens Sign Up My Group
        // Then the page sends them to Sign in
        // And no signed-in operation is called
    });
});
