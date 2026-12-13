// Regression script for KSK-005 (UI, through the screens): Check in at the kiosk.
// Skeleton written by tools/generators/regression from the @card:KSK-005 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-005 Check in at the kiosk', () => {
    test.fixme('A volunteer finds their name and checks in @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked on the tablet at "#/kiosk"
        // When "Ava Reed" types "Ava" on the kiosk, taps "Ava R." for "Today Sort", and taps the blue button
        // Then the kiosk says "Ava R." is checked in
        // And "Ava Reed"'s Assignment has Status "Checked In"
        // And the kiosk returns to the search screen with no name left on it
    });

    test.fixme('A walk-in signs the waiver and is added @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Walk-Ins" is unlocked on the tablet at "#/kiosk"
        // When a walk-up taps I'm new, enters "Wes Walker" for "Today Sort", signs "Warehouse Waiver" on the next step, and taps the blue button
        // Then the kiosk says "Wes W." is added
        // And a Contact "Wes Walker" with an Assignment on Shift "Today Sort" is saved
        // And a Waiver Signature for "Warehouse Waiver" is saved for "Wes Walker"
    });

    test.fixme('A retired kiosk cannot be unlocked @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @public @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" that "Casey Coordinator" retired
        // When someone opens the kiosk link for "Front Desk Tablet" at "#/kiosk" and enters its unlock code
        // Then the kiosk shows "This kiosk was turned off. Ask a coordinator to set it up again."
        // And no Portal Session is saved
    });

    test.fixme('The kiosk shows refusals in plain words on the step @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @negative @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | operation    | labelKey                | message                                                             |
        //   | unlockKiosk  | PW_Error_Ksk_Locked     | This kiosk is locked. Enter the unlock code.                        |
        //   | unlockKiosk  | PW_Error_Rate_Limited   | Too many tries. Wait a few minutes, then try again.                 |
        //   | kioskCheckIn | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access.  |
        //   | searchRoster | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.             |
        // And Kiosk.the case's operation is set to fail with the case's labelKey
        // When someone uses the step at "#/kiosk" that calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('A kiosk with no session shows the unlock screen @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And the tablet has no kiosk session
        // When someone opens the portal at "#/kiosk"
        // Then the page shows the unlock screen
        // And no signed-in kiosk operation was called
        // And the unlock request sent no session field
    });

    test.fixme('A 401 answer at the kiosk clears the session @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" is unlocked on the tablet at "#/kiosk"
        // And its Portal Session is revoked
        // When someone searches for "Ava" on the kiosk
        // Then the stored kiosk session is cleared and the unlock screen shows
        // And the session key appeared only in POST bodies, never in a URL or a log line
    });

    test.fixme('The kiosk works on a small screen and by keyboard @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @a11y
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" is unlocked on the tablet at "#/kiosk"
        // When someone uses the kiosk at 320 px wide with the browser zoomed to 200% using only the keyboard
        // Then every control is reachable with visible focus and nothing is cut off
        // And axe finds no WCAG 2.1 AA violations
    });

    test.fixme('The kiosk search list stays usable with 200 matches @card:KSK-005', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-005 @ui @op:Kiosk.searchRoster @kiosk @bulk @a11y
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Kiosk.searchRoster returns 200 results
        // When someone searches on the kiosk at "#/kiosk"
        // Then the list is paged, sorted by name, and every row is reachable by keyboard
    });
});
