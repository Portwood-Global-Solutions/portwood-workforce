// Regression script for MAT-003 (UI, through the screens): Find the right people for a shift.
// Skeleton written by tools/generators/regression from the @card:MAT-003 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-003 Find the right people for a shift', () => {
    test.fixme('A coordinator invites the top five people for a shift @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @api @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 8 active volunteers with Skill "Forklift", Saturday morning Availability, and email addresses
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery", picks the top five people, and clicks the blue button to invite them
        // Then the screen says 5 people were invited
        // And a Message is logged for each of the five people with Related Record ID set to Shift "Saturday Delivery"
        // And no Message is logged for the other 3 people
    });

    test.fixme('Each candidate shows why they ranked where they did @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And active volunteers "Ava Reed" with Skill "Forklift" and "Ben Ortiz" with no skills, both free Saturday morning
        // When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
        // Then each row shows its skills, availability, distance, reliability, and recent service parts of the score in words
        // And "Ava Reed" is above "Ben Ortiz" and her row says she has the Forklift skill
    });

    test.fixme('People who cannot take the shift are not listed @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @api @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Dee Park" with a Confirmed Assignment on another Shift at the same time as "Saturday Delivery"
        // And a volunteer "Ivy Inactive" with Volunteer Status "Inactive"
        // And an active volunteer "Ava Reed" free on Saturday morning
        // When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
        // Then "Ava Reed" is listed
        // And "Dee Park" and "Ivy Inactive" are not listed
    });

    test.fixme('The find people screen shows refusals in plain words @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @ui @op:Matching.inviteCandidates @op:Matching.rankCandidates @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | operation        | labelKey                | message                                                    |
        //   | rankCandidates   | PW_Error_Not_Found      | We couldn't find that. It may have been removed.           |
        //   | rankCandidates   | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.    |
        //   | inviteCandidates | PW_Error_Too_Many       | That is too many at once. Pick 200 or fewer and try again. |
        //   | inviteCandidates | PW_Error_Asg_Shift_Full | This shift is full. You can join the waitlist instead.     |
        // And Matching.the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" uses the find people screen for Shift "Saturday Delivery" until it calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The candidate list stays usable with 200 people @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates @bulk @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And rankCandidates returns 200 MatchCandidates
        // When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
        // Then the list is paged, sorted by score with the highest first, and every row is reachable by keyboard
    });

    test.fixme('The find people screen works by keyboard only @card:MAT-003', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates @a11y
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
