// Regression script for KSK-006 (UI, through the screens): Keep checking in when the internet drops.
// Skeleton written by tools/generators/regression from the @card:KSK-006 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-006 Keep checking in when the internet drops', () => {
    test.fixme('Check-ins made offline are sent when back online @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @api @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked who leads Shift "Today Sort"
        // And "Leo Lead" is signed in to the portal lead tools and opened "#/lead/offline" for "Today Sort" while online
        // When the device goes offline, "Leo Lead" checks in "Ava Reed", and the device comes back online
        // Then the page showed "Ava Reed" as checked in while offline, marked as waiting to send
        // And after reconnecting "Ava Reed"'s Assignment has Status "Checked In" with the Check-In Time from when the offline check-in was made
        // And the page no longer shows anything waiting to send
    });

    test.fixme('A check-in sent twice is counted once @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @api @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Leo Lead" checked in "Ava Reed" offline at "#/lead/offline"
        // When the device reconnects and the same offline check-in is sent twice
        // Then "Ava Reed"'s Assignment has one Check-In Time
        // And exactly one "Assignment Changed" event was published for that check-in
    });

    test.fixme('The offline roster expires at the end of the day @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Leo Lead" cached the roster for "Today Sort" at "#/lead/offline" today
        // When "Leo Lead" opens "#/lead/offline" after midnight in Location "North Warehouse"'s time zone with the device offline
        // Then the page says the saved roster is out of date and shows no names or emergency contacts
        // And the cached roster is removed from the device
    });

    test.fixme('The offline page shows refusals in plain words on the step @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @negative @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | operation          | labelKey                    | message                                                             |
        //   | getOfflineRoster   | PW_Error_Not_Authorized     | You can't do that. Sign in again, or ask a coordinator for access.  |
        //   | getOfflineRoster   | PW_Error_Hrs_Not_Your_Shift | You can only do this for shifts you lead.                           |
        //   | syncOfflineActions | PW_Error_Too_Many           | That is too many at once. Pick 200 or fewer and try again.          |
        // And Kiosk.the case's operation is set to fail with the case's labelKey
        // When "Leo Lead" uses the step at "#/lead/offline" that calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The offline page sends a signed-out person to Sign in @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And nobody is signed in to the portal
        // When the visitor opens the portal at "#/lead/offline"
        // Then the page shows Sign in
        // And no signed-in operation was called
    });

    test.fixme('A 401 answer on the offline page clears the session @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Leo Lead" is signed in to the portal lead tools
        // And his Portal Session is revoked
        // When "Leo Lead" opens the portal at "#/lead/offline"
        // Then the stored session is cleared and the page shows Sign in
        // And the session key appeared only in POST bodies, never in a URL or a log line
    });

    test.fixme('The offline page works on a small screen and by keyboard @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @a11y
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Leo Lead" is signed in to the portal lead tools
        // When "Leo Lead" opens "#/lead/offline" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
        // Then every control is reachable with visible focus and nothing is cut off
        // And axe finds no WCAG 2.1 AA violations
    });

    test.fixme('The offline sync results stay usable with 200 actions @card:KSK-006', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-006 @ui @op:Kiosk.syncOfflineActions @lead @bulk @a11y
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Kiosk.syncOfflineActions returns 200 RosterActionResults
        // When "Leo Lead" reconnects at "#/lead/offline"
        // Then the results list is paged and every row is reachable by keyboard
    });
});
