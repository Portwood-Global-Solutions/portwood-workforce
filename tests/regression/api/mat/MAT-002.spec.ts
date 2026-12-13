// Regression script for MAT-002 (API, through the Apex REST resources): Matching service: skills.
// Skeleton written by tools/generators/regression from the @card:MAT-002 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-002 Matching service: skills', () => {
    test.fixme(
        'The skill catalog, for filters on public pages and the profile @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.listSkills @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Skill "Old Skill" with Active unchecked
            // When a visitor with no session posts to portwood/v1/matching/listSkills
            // Then the answer is HTTP 200 with SkillViews for "Forklift" and "Spanish"
            // And "Old Skill" is not in the answer
            // And each SkillView has only skillId, name, and category
        }
    );

    test.fixme('The skill catalog with 200 skills stays in budget @card:MAT-002', { tag: '@api' }, async () => {
        // Tags: @card:MAT-002 @api @op:Matching.listSkills @public @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 200 active Skills
        // When a visitor with no session posts to portwood/v1/matching/listSkills
        // Then the answer holds 202 SkillViews
        // And the call uses at most 1 SOQL query, 0 DML statements, and 200 ms of CPU
    });

    test.fixme("The signed-in volunteer's skills and weekly availability @card:MAT-002", { tag: '@api' }, async () => {
        // Tags: @card:MAT-002 @api @op:Matching.getMySkillsAndAvailability @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert"
        // And "Ava Reed" has Availability on Saturday from 08:00 to 13:00
        // And another volunteer "Ben Ortiz" with Volunteer Skill "Spanish"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/matching/getMySkillsAndAvailability
        // Then the answer is HTTP 200 with a SkillsAndAvailability holding:
        //   | part         | value                       |
        //   | skills       | Forklift                    |
        //   | availability | Saturday 08:00 to 13:00     |
        // And nothing about "Ben Ortiz" is in the answer
    });

    test.fixme(
        "Replace the signed-in volunteer's skills and weekly availability @card:MAT-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" and Availability on Monday from 18:00 to 21:00
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with:
            //   """json
            //   {
            //     "value": {
            //       "skills": [{ "skillId": "{Skill Spanish}", "level": "Expert" }],
            //       "availability": [{ "dayOfWeek": "Saturday", "startTime": "08:00", "endTime": "12:00" }],
            //       "maxDistanceKm": 25
            //     }
            //   }
            //   """
            // Then the answer is HTTP 200 with the saved SkillsAndAvailability
            // And "Ava Reed" has exactly one Volunteer Skill (PW_Volunteer_Skill__c), for Skill "Spanish"
            // And "Ava Reed" has exactly one Availability (PW_Availability__c), with Day of Week "Saturday", Start Time 08:00, and End Time 12:00
            // And the Monday Availability and the Forklift Volunteer Skill are gone
        }
    );

    test.fixme(
        'Save my skills and availability is refused: The end time must be after the start time @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with one availability slot on Saturday from "12:00" to "08:00"
            // Then the answer is HTTP 400 with label key "PW_Error_Mat_Bad_Time"
            // And "Ava Reed"'s Volunteer Skills and Availability are unchanged
        }
    );

    test.fixme(
        'Save my skills and availability is refused for bad answers @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // And these cases, each tried on its own:
            //   | bad answer                                   |
            //   | a startTime of "25:00"                        |
            //   | a dayOfWeek of "Someday"                      |
            //   | a skill level of "Wizard"                     |
            //   | effectiveTo before effectiveFrom              |
            // When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with the case's bad answer
            // Then the answer is HTTP 400 with label key "PW_Error_Validation"
            // And "Ava Reed"'s Volunteer Skills and Availability are unchanged
        }
    );

    test.fixme(
        'Save my skills and availability refuses a skill Id that is not a Skill @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed"
            // And another volunteer "Ben Ortiz"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with a skillId that is the Id of Contact "Ben Ortiz"
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no Volunteer Skill is saved for "Ava Reed" or "Ben Ortiz"
        }
    );

    test.fixme(
        'Matching skills refuses a missing, expired, or forged session @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.getMySkillsAndAvailability @op:Matching.saveMySkillsAndAvailability @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed"
            // And these cases, each tried on its own:
            //   | operation                   | session                                                                   |
            //   | getMySkillsAndAvailability  | no session                                                                |
            //   | getMySkillsAndAvailability  | a blank session                                                           |
            //   | getMySkillsAndAvailability  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | getMySkillsAndAvailability  | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | getMySkillsAndAvailability  | a forged session key that matches no Portal Session                       |
            //   | saveMySkillsAndAvailability | no session                                                                |
            //   | saveMySkillsAndAvailability | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | saveMySkillsAndAvailability | a forged session key that matches no Portal Session                       |
            //   | saveMySkillsAndAvailability | a portal session with Sign-In Type "Kiosk" (no self scope)                |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/matching/the case's operation with that session
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Matching service
        }
    );

    test.fixme(
        "One volunteer's skills and availability (Volunteer 360 Skills and Availability tab) @card:MAT-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.getSkillsAndAvailability
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert" and Availability on Saturday from 08:00 to 13:00
            // When "Casey Coordinator" calls Matching.getSkillsAndAvailability with:
            //   """json
            //   { "contactId": "{Contact Ava Reed}" }
            //   """
            // Then the call succeeds and returns skills "Forklift" and availability "Saturday 08:00 to 13:00"
        }
    );

    test.fixme(
        'Get skills and availability is refused for a person who does not exist @card:MAT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-002 @api @op:Matching.getSkillsAndAvailability @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Matching.getSkillsAndAvailability with the Id of a deleted Contact
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme('Get skills and availability runs in user mode @card:MAT-002', { tag: '@api' }, async () => {
        // Tags: @card:MAT-002 @api @op:Matching.getSkillsAndAvailability @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And an active volunteer "Ava Reed" with Volunteer Skill "Forklift"
        // When "Una Unlisted" calls Matching.getSkillsAndAvailability for "Ava Reed"
        // Then the call returns no skills or is refused
    });
});
