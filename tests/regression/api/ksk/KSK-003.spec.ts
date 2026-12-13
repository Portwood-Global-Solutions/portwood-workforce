// Regression script for KSK-003 (API, through the Apex REST resources): Kiosk service: offline.
// Skeleton written by tools/generators/regression from the @card:KSK-003 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-003 Kiosk service: offline', () => {
    test.fixme(
        "Today's roster for a lead's device to cache, with emergency contacts @card:KSK-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-003 @api @op:Kiosk.getOfflineRoster @lead
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And Shift "Today Sort" has Lead Volunteer "Leo Lead"
            // And "Ava Reed" has Emergency Contact Name "Al Reed" and Emergency Contact Phone "555-0110"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/kiosk/getOfflineRoster with:
            //   """json
            //   { "shiftId": "{Shift Today Sort}" }
            //   """
            // Then the answer is HTTP 200 with an OfflineRoster whose shiftName is "Today Sort", cachedAt is now, and expiresAt is the end of today in "America/Chicago"
            // And its people list "Ava Reed" with status "Confirmed"
            // And its emergencyContacts hold one EmergencyContact for "Ava Reed" with name "Al Reed" and phone "555-0110"
        }
    );

    test.fixme(
        "Today's rosters at the kiosk's place, for the kiosk to cache @card:KSK-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-003 @api @op:Kiosk.getKioskOfflineRoster @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a Shift "South Sort" today at Location "South Pantry"
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And "Ava Reed" has Emergency Contact Name "Al Reed" and Emergency Contact Phone "555-0110"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Check-In"
            // And "Front Desk Tablet" has an unlocked kiosk session
            // When the kiosk posts to portwood/v1/kiosk/getKioskOfflineRoster with no inputs
            // Then the answer is HTTP 200 with one OfflineRoster, for "Today Sort", that lists "Ava Reed"
            // And no OfflineRoster is for "South Sort"
            // And every OfflineRoster has an empty emergencyContacts list and expiresAt at the end of today in "America/Chicago"
        }
    );

    test.fixme(
        'Get offline roster is refused for a shift the lead does not lead @card:KSK-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-003 @api @op:Kiosk.getOfflineRoster @lead @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And a Shift "South Sort" today at Location "South Pantry" with Lead Volunteer "Rita Other"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/kiosk/getOfflineRoster with the Id of Shift "South Sort"
            // Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Your_Shift"
            // And no emergency contact is in the answer
        }
    );

    test.fixme(
        'Replay check-ins made without signal, once each, in the order they happened @card:KSK-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And Shift "Today Sort" has Lead Volunteer "Leo Lead"
            // And a volunteer "Ben Ortiz" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with:
            //   """json
            //   {
            //     "actions": [
            //       { "assignmentId": "{Ava Reed's Assignment}", "action": "CheckOut", "at": "{1 hour ago}", "clientRef": "dev1-0003" },
            //       { "assignmentId": "{Ava Reed's Assignment}", "action": "CheckIn", "at": "{3 hours ago}", "clientRef": "dev1-0001" },
            //       { "assignmentId": "{Ben Ortiz's Assignment}", "action": "CheckIn", "at": "{2 hours ago}", "clientRef": "dev1-0002" }
            //     ]
            //   }
            //   """
            // Then the answer is HTTP 200 with 3 RosterActionResults, none with an errorKey
            // And "Ava Reed"'s Assignment has Check-In Time 3 hours ago, Check-Out Time 1 hour ago, Hours 2.00, and Status "Completed"
            // And "Ben Ortiz"'s Assignment has Check-In Time 2 hours ago and Status "Checked In"
            // And "Assignment Changed" events (PW_Assignment_Changed__e) are published in the order the actions happened
            // And "Ava Reed"'s Assignment has Offline Actions Applied holding "dev1-0001" and "dev1-0003"
        }
    );

    test.fixme('A kiosk replays its offline check-ins @card:KSK-003', { tag: '@api' }, async () => {
        // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/syncOfflineActions with one CheckIn for "Ava Reed"'s Assignment at 10 minutes ago with clientRef "kiosk-0001"
        // Then the answer is HTTP 200 with 1 RosterActionResult whose status is "Checked In"
        // And "Ava Reed"'s Assignment has Check-In Time 10 minutes ago
    });

    test.fixme('A replayed action with the same clientRef is applied once @card:KSK-003', { tag: '@api' }, async () => {
        // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And Shift "Today Sort" has Lead Volunteer "Leo Lead"
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // And "Leo Lead" already synced a CheckIn for "Ava Reed"'s Assignment at 3 hours ago with clientRef "dev1-0001"
        // When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with the same CheckIn and clientRef "dev1-0001" again
        // Then the answer is HTTP 200 and the result for "dev1-0001" shows the Assignment as already "Checked In"
        // And "Ava Reed"'s Assignment still has Check-In Time 3 hours ago
        // And no new "Assignment Changed" event is published
    });

    test.fixme("One offline action outside the lead's shifts fails alone @card:KSK-003", { tag: '@api' }, async () => {
        // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And Shift "Today Sort" has Lead Volunteer "Leo Lead"
        // And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today led by "Rita Other"
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with a CheckIn for "Ava Reed"'s Assignment and a CheckIn for "Avery Rhodes"'s Assignment
        // Then the result for "Ava Reed" has no errorKey and her Assignment has Status "Checked In"
        // And the result for "Avery Rhodes" has errorKey "PW_Error_Hrs_Not_Your_Shift"
        // And "Avery Rhodes"'s Assignment keeps Status "Confirmed"
    });

    test.fixme('Sync offline actions is refused for more than 200 actions @card:KSK-003', { tag: '@api' }, async () => {
        // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with 201 actions
        // Then the answer is HTTP 400 with label key "PW_Error_Too_Many"
        // And no Assignment changes
    });

    test.fixme('Sync 200 offline actions in one call @card:KSK-003', { tag: '@api' }, async () => {
        // Tags: @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @bulk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And "Leo Lead" leads a Shift "Big Sort" today with 200 Assignments with Status "Confirmed"
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with a CheckIn for each of the 200 Assignments
        // Then the call uses at most 4 SOQL queries, 2 DML statements, and 3000 ms of CPU
        // And all 200 Assignments have Status "Checked In"
    });

    test.fixme(
        'Kiosk offline refuses a missing, expired, or forged session @card:KSK-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-003 @api @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @kiosk @negative @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And Shift "Today Sort" has Lead Volunteer "Leo Lead"
            // And these cases, each tried on its own:
            //   | operation          | session                                                                |
            //   | getOfflineRoster   | no session                                                             |
            //   | getOfflineRoster   | a blank session                                                        |
            //   | getOfflineRoster   | a portal session with Sign-In Type "Lead" that expired 1 minute ago    |
            //   | getOfflineRoster   | a portal session with Sign-In Type "Lead" that was revoked             |
            //   | getOfflineRoster   | a forged session key that matches no Portal Session                    |
            //   | getOfflineRoster   | a portal session with Sign-In Type "Kiosk" (no lead scope)             |
            //   | syncOfflineActions | no session                                                             |
            //   | syncOfflineActions | a portal session with Sign-In Type "Kiosk" that was revoked            |
            //   | syncOfflineActions | a forged session key that matches no Portal Session                    |
            //   | syncOfflineActions | a portal session with Sign-In Type "Magic Link" (no lead or kiosk scope) |
            // And the caller has the case's session
            // When the portal posts to portwood/v1/kiosk/the case's operation with that session and a valid body for Shift "Today Sort"
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Kiosk service
        }
    );
});
