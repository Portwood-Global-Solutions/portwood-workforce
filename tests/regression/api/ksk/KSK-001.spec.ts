// Regression script for KSK-001 (API, through the Apex REST resources): Kiosk service: devices.
// Skeleton written by tools/generators/regression from the @card:KSK-001 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-001 Kiosk service: devices', () => {
    test.fixme(
        'Register a kiosk and make its link and one-time unlock code @card:KSK-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-001 @api @op:Kiosk.registerDevice @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Kiosk.registerDevice with:
            //   """json
            //   {
            //     "draft": {
            //       "name": "Front Desk Tablet",
            //       "locationId": "{Location North Warehouse}",
            //       "modes": ["Check-In", "Waivers", "Walk-Ins"]
            //     }
            //   }
            //   """
            // Then the call succeeds and returns a KioskSetupResult with a deviceId, a kioskUrl, and an unlockCode
            // And the kioskUrl carries the device key after "#"
            // And one Kiosk Device (PW_Kiosk_Device__c) is saved with:
            //   | field                                    | value                             |
            //   | Kiosk Device Name                        | Front Desk Tablet                 |
            //   | Location (PW_Location__c)                | North Warehouse                   |
            //   | Modes (PW_Kiosk_Mode__c)                 | Check-In;Waivers;Walk-Ins         |
            //   | Active (PW_Active__c)                    | true                              |
            //   | Paired By (PW_Paired_By__c)              | Casey Coordinator                 |
            //   | Device Token Digest (PW_Device_Digest__c) | the SHA-256 digest of the device key |
            //   | Kiosk PIN Digest (PW_Unlock_Digest__c)   | the SHA-256 digest of the unlock code |
            // And neither the device key nor the unlock code is stored in plain text on any record
        }
    );

    test.fixme('Register device is refused when the setup is not complete @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.registerDevice @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | problem                                  |
        //   | the name is blank                        |
        //   | there is no locationId and no eventId    |
        //   | modes is empty                           |
        //   | modes holds "Sell Snacks"                |
        // When "Casey Coordinator" calls Kiosk.registerDevice with a draft where the case's problem
        // Then the call is refused with "PW_Error_Validation"
        // And no Kiosk Device is saved
    });

    test.fixme('Register device runs in user mode @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.registerDevice @negative @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls Kiosk.registerDevice for "Back Door Tablet" at Location "North Warehouse"
        // Then the call is refused
        // And no Kiosk Device is saved
    });

    test.fixme(
        'Register device stays within budget with 200 kiosks on file @card:KSK-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-001 @api @op:Kiosk.registerDevice @bulk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 200 Kiosk Devices at Location "North Warehouse"
            // When "Casey Coordinator" calls Kiosk.registerDevice for "Tablet 201" at Location "North Warehouse"
            // Then the call uses at most 2 SOQL queries, 2 DML statements, and 500 ms of CPU
        }
    );

    test.fixme('Registered kiosks @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.listDevices @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Last Seen At 10 minutes ago
        // And a Kiosk Device "Old Tablet" at Location "South Pantry" with Active false
        // When "Casey Coordinator" calls Kiosk.listDevices
        // Then the call succeeds and returns these KioskDeviceViews:
        //   | name              | locationName    | status  | lastUsedAt     |
        //   | Front Desk Tablet | North Warehouse | Active  | 10 minutes ago |
        //   | Old Tablet        | South Pantry    | Retired |                |
        // And no KioskDeviceView holds a device key, an unlock code, or a digest
    });

    test.fixme('Turn a kiosk off and revoke its sessions @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.retireDevice
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" that is unlocked with 2 open Portal Sessions with Sign-In Type "Kiosk"
        // When "Casey Coordinator" calls Kiosk.retireDevice with the Id of Kiosk Device "Front Desk Tablet"
        // Then the call succeeds and returns a KioskDeviceView with status "Retired"
        // And Kiosk Device "Front Desk Tablet" has Active false
        // And both of its Portal Sessions have Revoked checked
    });

    test.fixme('Retire device is refused for an Id that is not a kiosk @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.retireDevice @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Kiosk.retireDevice with the Id of a deleted Kiosk Device
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'Turn a tablet into a kiosk with its device key and unlock code; rate-limited @card:KSK-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-001 @api @op:Kiosk.unlockKiosk @public
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Casey Coordinator" registered Kiosk Device "Front Desk Tablet" at Location "North Warehouse" and got its device key and unlock code
            // And nobody is signed in to the portal
            // When the tablet posts to portwood/v1/kiosk/unlockKiosk with:
            //   """json
            //   { "request": { "deviceKey": "{device key}", "unlockCode": "{unlock code}" } }
            //   """
            // Then the answer is HTTP 200 with a KioskSessionInfo whose deviceName is "Front Desk Tablet" and locationName is "North Warehouse"
            // And a Portal Session (PW_Portal_Session__c) is saved with Sign-In Type "Kiosk", Kiosk Device "Front Desk Tablet", and a Session Key Digest, not the session key
            // And Kiosk Device "Front Desk Tablet" has Last Seen At now
            // And the answer holds only the KioskSessionInfo fields
        }
    );

    test.fixme(
        'Unlock kiosk is refused: This kiosk is locked. Enter the unlock code @card:KSK-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
            // When the tablet posts to portwood/v1/kiosk/unlockKiosk with the right device key and the unlock code "000000"
            // Then the answer is HTTP 400 with label key "PW_Error_Ksk_Locked"
            // And no Portal Session is saved
        }
    );

    test.fixme('An unlock code works only once @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a registered Kiosk Device "Front Desk Tablet" that was already unlocked once with its unlock code
        // And Kiosk Device "Front Desk Tablet" has Unlocked On set
        // When a second tablet posts to portwood/v1/kiosk/unlockKiosk with the same device key and unlock code
        // Then the answer is HTTP 400 with label key "PW_Error_Ksk_Locked"
    });

    test.fixme(
        'Unlock kiosk is refused: This kiosk was turned off. Ask a coordinator to set it up again @card:KSK-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
            // And "Casey Coordinator" retired Kiosk Device "Front Desk Tablet"
            // When the tablet posts to portwood/v1/kiosk/unlockKiosk with that device key and unlock code
            // Then the answer is HTTP 400 with label key "PW_Error_Ksk_Retired"
            // And no Portal Session is saved
        }
    );

    test.fixme('Too many wrong unlock codes are refused @card:KSK-001', { tag: '@api' }, async () => {
        // Tags: @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative @security
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
        // And the Portwood Settings Kiosk Unlock Tries per Hour is 5
        // And the tablet already sent 5 wrong unlock codes for that device key from the same IP this hour
        // When the tablet posts to portwood/v1/kiosk/unlockKiosk with the right device key and the right unlock code
        // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
        // And no Portal Session is saved
        // And the Rate Limit Bucket holds a digest, not the device key or the IP
    });
});
