// Regression script for KSK-006 (API, through the Apex REST resources): Keep checking in when the internet drops.
// Skeleton written by tools/generators/regression from the @card:KSK-006 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-006 Keep checking in when the internet drops', () => {
    test.fixme('Check-ins made offline are sent when back online @card:KSK-006', { tag: '@api' }, async () => {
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

    test.fixme('A check-in sent twice is counted once @card:KSK-006', { tag: '@api' }, async () => {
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
});
