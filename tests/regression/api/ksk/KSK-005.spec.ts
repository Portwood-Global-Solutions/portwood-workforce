// Regression script for KSK-005 (API, through the Apex REST resources): Check in at the kiosk.
// Skeleton written by tools/generators/regression from the @card:KSK-005 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-005 Check in at the kiosk', () => {
    test.fixme('A volunteer finds their name and checks in @card:KSK-005', { tag: '@api' }, async () => {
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

    test.fixme('A walk-in signs the waiver and is added @card:KSK-005', { tag: '@api' }, async () => {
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

    test.fixme('A retired kiosk cannot be unlocked @card:KSK-005', { tag: '@api' }, async () => {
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
});
