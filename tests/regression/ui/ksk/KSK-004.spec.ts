// Regression script for KSK-004 (UI, through the screens): Set up a check-in kiosk.
// Skeleton written by tools/generators/regression from the @card:KSK-004 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-004 Set up a check-in kiosk', () => {
    test.fixme('An admin registers a tablet and sees its code once @card:KSK-004', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-004 @api @ui @op:Kiosk.listDevices @op:Kiosk.registerDevice @op:Kiosk.retireDevice
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And "Andy Admin" is signed in to the Console
        // When "Andy Admin" opens the Console at "#/kiosks", starts Set up a kiosk, names it "Front Desk Tablet", picks Location "North Warehouse", clicks the blue button through Publish, closes the code, and reopens "Front Desk Tablet"
        // Then the setup showed the kiosk link and the unlock code once
        // And the reopened kiosk shows no unlock code and no device key
        // And one Kiosk Device "Front Desk Tablet" is saved with Active true
    });

    test.fixme('A retired kiosk can no longer check people in @card:KSK-004', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-004 @api @ui @op:Kiosk.kioskCheckIn @negative @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/kiosks", picks "Front Desk Tablet", clicks Turn off, and confirms
        // Then the list shows "Front Desk Tablet" as turned off
        // And the kiosk's next call to portwood/v1/kiosk/kioskCheckIn answers HTTP 401 with label key "PW_Error_Not_Authorized"
    });

    test.fixme('Each kiosk shows when it was last used @card:KSK-004', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-004 @ui @op:Kiosk.listDevices @op:Kiosk.registerDevice @op:Kiosk.retireDevice
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" with Last Seen At 10 minutes ago
        // And a Kiosk Device "Back Door Tablet" that was never unlocked
        // When "Casey Coordinator" opens the Console at "#/kiosks"
        // Then "Front Desk Tablet" shows it was last used 10 minutes ago
        // And "Back Door Tablet" shows it was never used
    });

    test.fixme(
        'The kiosk setup screen shows refusals in plain words on the step @card:KSK-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:KSK-004 @ui @op:Kiosk.registerDevice @op:Kiosk.retireDevice @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And these cases, each tried on its own:
            //   | operation      | labelKey            | message                                                  |
            //   | registerDevice | PW_Error_Validation | Something needs a fix. Check the answers marked in red.  |
            //   | retireDevice   | PW_Error_Not_Found  | We couldn't find that. It may have been removed.         |
            // And Kiosk.the case's operation is set to fail with the case's labelKey
            // When "Casey Coordinator" runs the step on "#/kiosks" that calls the case's operation
            // Then the step shows the case's message
        }
    );

    test.fixme('The kiosk list stays usable with 200 kiosks @card:KSK-004', { tag: '@ui' }, async () => {
        // Tags: @card:KSK-004 @ui @op:Kiosk.listDevices @bulk @a11y
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Kiosk.listDevices returns 200 kiosks
        // When "Casey Coordinator" opens the Console at "#/kiosks"
        // Then the list is paged, sorted, and every row is reachable by keyboard
        // And axe finds no WCAG 2.1 AA violations
    });
});
