// Regression script for MAT-004 (API, through the Apex REST resources): Tell us your skills and when you are free.
// Skeleton written by tools/generators/regression from the @card:MAT-004 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-004 Tell us your skills and when you are free', () => {
    test.fixme('A volunteer adds two skills and weekend mornings @card:MAT-004', { tag: '@api' }, async () => {
        // Tags: @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with no skills and no Availability
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/my-skills", picks "Forklift" and "Spanish", picks Saturday and Sunday from 08:00 to 12:00, and clicks the blue button
        // Then the page shows her two skills and two free times
        // And "Ava Reed" has Volunteer Skills "Forklift" and "Spanish"
        // And "Ava Reed" has Availability on Saturday and Sunday from 08:00 to 12:00
    });

    test.fixme('Shift picks change after saving @card:MAT-004', { tag: '@api' }, async () => {
        // Tags: @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with no skills and Availability only on Monday from 18:00 to 21:00
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" adds Skill "Forklift" and Saturday 08:00 to 13:00 on "#/my-skills", saves, and opens her suggested shifts
        // Then "Saturday Delivery" is among the suggested shifts
        // And it was not suggested before she saved
    });

    test.fixme('An invite accepted signs the volunteer up @card:MAT-004', { tag: '@api' }, async () => {
        // Tags: @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @public
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
        // And "Ava Reed" was invited to Shift "Saturday Delivery" and is eligible
        // When "Ava Reed" opens the invite link from her email in the portal with no session
        // Then the page says she is signed up for "Saturday Delivery"
        // And "Ava Reed" has an Assignment on Shift "Saturday Delivery" with Status "Confirmed"
        // And the page sent no session field to acceptInvite
    });
});
