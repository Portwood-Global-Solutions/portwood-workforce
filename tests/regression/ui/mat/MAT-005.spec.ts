// Regression script for MAT-005 (UI, through the screens): See skills and free times on a record.
// Skeleton written by tools/generators/regression from the @card:MAT-005 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-005 See skills and free times on a record', () => {
    test.fixme('Skills show with their level @card:MAT-005', { tag: '@ui' }, async () => {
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

    test.fixme('Free times show as a week grid @card:MAT-005', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with Availability on Saturday from 08:00 to 13:00 and on Monday from 18:00 to 21:00
        // When "Casey Coordinator" opens Contact "Ava Reed"
        // Then the card shows a Monday to Sunday grid with Saturday morning and Monday evening marked free, in words as well as color
    });

    test.fixme('A person with none says so @card:MAT-005', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Cy Lane" with no Volunteer Skills and no Availability
        // When "Casey Coordinator" opens Contact "Cy Lane"
        // Then the card says no skills or free times are saved yet
    });

    test.fixme('The skills card shows "not found" in plain words @card:MAT-005', { tag: '@ui' }, async () => {
        // Tags: @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Matching.getSkillsAndAvailability is set to fail with "PW_Error_Not_Found"
        // When "Casey Coordinator" opens Contact "Ava Reed"
        // Then the card shows "We couldn't find that. It may have been removed."
    });

    test.fixme(
        'The skills card links to the Console and passes accessibility checks @card:MAT-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability @a11y
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" opens Contact "Ava Reed"
            // Then the "Open in Console" link points at the Console route for "Ava Reed"'s skills and availability
            // And the card is usable by keyboard only and the sa11y check finds no violations
        }
    );
});
