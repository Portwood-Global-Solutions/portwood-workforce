// Regression script for MAT-005 (API, through the Apex REST resources): See skills and free times on a record.
// Skeleton written by tools/generators/regression from the @card:MAT-005 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-005 See skills and free times on a record', () => {
    test.fixme('Skills show with their level @card:MAT-005', { tag: '@api' }, async () => {
        // Tags: @card:MAT-005 @api @ui @op:Matching.getSkillsAndAvailability
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert" and "Spanish" at Level "Beginner"
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" opens Contact "Ava Reed" from the Contacts list view
        // Then the skills card shows "Forklift" with "Expert" and "Spanish" with "Beginner"
    });
});
