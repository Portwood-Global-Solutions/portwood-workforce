// Regression script for KSK-002 (API, through the Apex REST resources): Kiosk service: check in.
// Skeleton written by tools/generators/regression from the @card:KSK-002 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-002 Kiosk service: check in', () => {
    test.fixme(
        "Find people on today's roster at this kiosk by name or QR code @card:KSK-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today at Location "South Pantry"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/searchRoster with:
            //   """json
            //   { "searchText": "Av" }
            //   """
            // Then the answer is HTTP 200 with one KioskSearchResult
            // And its displayName is "Ava R." and its shiftName is "Today Sort"
            // And the answer has no email, phone, Contact Id, or full last name
            // And "Avery Rhodes" at Location "South Pantry" is not in the answer
        }
    );

    test.fixme(
        'Search roster finds a person by the QR code on their assignment @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText set to the QR code of "Ava Reed"'s Assignment
            // Then the answer is HTTP 200 with one KioskSearchResult for "Ava R."
        }
    );

    test.fixme('Search roster is refused for a blank search @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText ""
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
    });

    test.fixme(
        "Search roster stays within budget with 200 people on today's roster @card:KSK-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk @bulk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 200 volunteers named "Sam Test 1" to "Sam Test 200" with Assignments on Shift "Today Sort"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText "Sam"
            // Then the call uses at most 4 SOQL queries, 0 DML statements, and 800 ms of CPU
        }
    );

    test.fixme(
        'Check someone in at the kiosk and list any waivers they must sign first @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
            // And "Ava Reed" has no Waiver Signature for "Warehouse Waiver"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Id of "Ava Reed"'s Assignment
            // Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Checked In" and displayName is "Ava R."
            // And its waiversToSign lists "Warehouse Waiver" for "Ava Reed"
            // And "Ava Reed"'s Assignment has Status "Checked In" and Check-In Time now
            // And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with Old Status "Confirmed" and New Status "Checked In"
        }
    );

    test.fixme(
        "Kiosk check in is refused: That person isn't on today's list at this kiosk @card:KSK-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today at Location "South Pantry"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Id of "Avery Rhodes"'s Assignment
            // Then the answer is HTTP 400 with label key "PW_Error_Ksk_Not_Here"
            // And "Avery Rhodes"'s Assignment keeps Status "Confirmed"
        }
    );

    test.fixme(
        'Check-in at the kiosk is refused for an Id that is not an assignment @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk @negative @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Contact Id of "Ava Reed" as the assignmentId
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
        }
    );

    test.fixme('Check someone out at the kiosk; hours come from the times @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In" and Check-In Time 3 hours ago
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
        // Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Completed"
        // And "Ava Reed"'s Assignment has Check-Out Time now and Hours 3.00
        // And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with New Status "Completed"
    });

    test.fixme('Check-out reminds the person to return borrowed equipment @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In"
        // And "Ava Reed" has an Equipment Loan for Equipment "Safety Vest" with Status "Out" on that Assignment
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
        // Then the KioskCheckInResult's equipmentDue lists "Safety Vest"
    });

    test.fixme('Kiosk check-out is refused for someone not checked in @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Confirmed"
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
        // Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Checked_In"
        // And "Ava Reed"'s Assignment has no Check-Out Time
    });

    test.fixme(
        'Register a walk-up at the kiosk; they sign the waiver next @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Walk-Ins" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskWalkIn with:
            //   """json
            //   {
            //     "request": {
            //       "shiftId": "{Shift Today Sort}",
            //       "firstName": "Wes",
            //       "lastName": "Walker",
            //       "email": "wes.walker@example.org",
            //       "emergencyContactName": "Wanda Walker",
            //       "emergencyContactPhone": "555-0142"
            //     }
            //   }
            //   """
            // Then the answer is HTTP 200 with a KioskCheckInResult whose displayName is "Wes W."
            // And its waiversToSign lists "Warehouse Waiver" for "Wes Walker"
            // And a Contact "Wes Walker" is saved with Emergency Contact Name "Wanda Walker"
            // And an Assignment on Shift "Today Sort" is saved for "Wes Walker" with Source "Kiosk"
        }
    );

    test.fixme(
        'A walk-up who is already a Contact is matched, not duplicated @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Contact "Wes Walker" with Email "wes.walker@example.org"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskWalkIn for "Wes Walker" with email "wes.walker@example.org" on Shift "Today Sort"
            // Then there is still exactly one Contact with Email "wes.walker@example.org"
            // And the new Assignment is linked to that Contact
        }
    );

    test.fixme(
        'Kiosk walk-in is refused when the request does not fit this kiosk @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk @negative @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Shift "South Sort" today at Location "South Pantry"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // And these cases, each tried on its own:
            //   | request                                                | status | labelKey              |
            //   | a blank firstName for Shift "Today Sort"               | 400    | PW_Error_Validation   |
            //   | email "not-an-email" for Shift "Today Sort"            | 400    | PW_Error_Validation   |
            //   | a complete walk-up for Shift "South Sort"              | 400    | PW_Error_Ksk_Not_Here |
            //   | a complete walk-up whose shiftId is a Contact Id       | 401    | PW_Error_Not_Authorized |
            // When the kiosk posts to portwood/v1/kiosk/kioskWalkIn with the case's request
            // Then the answer is HTTP the case's status with label key the case's labelKey
            // And no Contact or Assignment is saved
        }
    );

    test.fixme('Scan an event ticket at a kiosk in Tickets mode @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an Event "Spring Gala" at Location "North Warehouse" that starts in 1 hour with Status "Published"
        // And a Registration for "Ava Reed" on Event "Spring Gala" with Status "Registered", Party Size 3, and QR Code "GALA-0001"
        // And a Kiosk Device "Gala Door" for Event "Spring Gala" with Modes "Tickets" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with:
        //   """json
        //   { "ticketCode": "GALA-0001" }
        //   """
        // Then the answer is HTTP 200 with a ScanResult whose outcome is "Admitted" and partySize is 3
        // And the Registration has Status "Attended"
        // And its Attendees (PW_Attendee__c) are checked in, as the staff ticket scan does
    });

    test.fixme('A kiosk ticket scan reports what it found @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an Event "Spring Gala" with Status "Published" and an Event "Fall Fair" with Status "Published"
        // And a Kiosk Device "Gala Door" for Event "Spring Gala" with Modes "Tickets" is unlocked with a kiosk session
        // And these cases, each tried on its own:
        //   | ticket                                                                 | outcome         |
        //   | a Registration on "Spring Gala" with Status "Attended"                  | AlreadyAdmitted |
        //   | a Registration on "Fall Fair" with Status "Registered"                  | WrongEvent      |
        //   | a Registration on "Spring Gala" with Status "Cancelled"                 | Cancelled       |
        //   | a QR Code "NOPE-9999" that matches no Registration                      | NotFound        |
        // And the case's ticket
        // When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with that ticket's QR Code
        // Then the answer is HTTP 200 with a ScanResult whose outcome is the case's outcome
    });

    test.fixme('Kiosk ticket scan is refused for a blank code @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk @negative
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Kiosk Device "Gala Door" with Modes "Tickets" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with ticketCode ""
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
    });

    test.fixme('Hand out or take back equipment @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an Equipment "Safety Vest" kept at Location "North Warehouse" with How Many 1
        // And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In"
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskEquipment with:
        //   """json
        //   { "request": { "assignmentId": "{Ava Reed's Assignment}", "equipmentIds": ["{Equipment Safety Vest}"], "action": "CheckOut" } }
        //   """
        // Then the answer is HTTP 200 with an EquipmentView for "Safety Vest" with available false and heldByName "Ava R."
        // And an Equipment Loan (PW_Equipment_Loan__c) is saved with Item "Safety Vest", Borrowed By "Ava Reed", Assignment "Ava Reed"'s Assignment, Lent At now, and Status "Out"
    });

    test.fixme('Returned equipment is available again @card:KSK-002', { tag: '@api' }, async () => {
        // Tags: @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk
        // Given the default Portwood Settings with Kiosk On checked
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Location "South Pantry" with Time Zone "America/Chicago"
        // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
        // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has an Equipment Loan for Equipment "Safety Vest" with Status "Out" on her Assignment on Shift "Today Sort"
        // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
        // When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "Return" for "Safety Vest" and "Ava Reed"'s Assignment
        // Then the EquipmentView for "Safety Vest" has available true
        // And the Equipment Loan has Status "Returned" and Returned At now
    });

    test.fixme(
        'Kiosk equipment is refused: That item is already checked out @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk @negative
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an Equipment "Safety Vest" kept at Location "North Warehouse" with How Many 1
            // And a volunteer "Ben Ortiz" has an Equipment Loan for "Safety Vest" with Status "Out"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "CheckOut" for "Safety Vest" and "Ava Reed"'s Assignment
            // Then the answer is HTTP 400 with label key "PW_Error_Ksk_Equipment_Out"
            // And "Ava Reed" has no Equipment Loan
        }
    );

    test.fixme(
        'Kiosk equipment is refused for an item kept at another location @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk @negative @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an Equipment "Pantry Cart" kept at Location "South Pantry"
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "CheckOut" for "Pantry Cart" and "Ava Reed"'s Assignment
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no Equipment Loan is saved
        }
    );

    test.fixme(
        'Kiosk check in refuses a missing, expired, or forged session @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-002 @api @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @kiosk @negative @security
            // Given the default Portwood Settings with Kiosk On checked
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Location "South Pantry" with Time Zone "America/Chicago"
            // And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
            // And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse"
            // And these cases, each tried on its own:
            //   | operation       | session                                                                  |
            //   | searchRoster    | no session                                                               |
            //   | searchRoster    | a blank session                                                          |
            //   | searchRoster    | a portal session with Sign-In Type "Kiosk" that expired 1 minute ago     |
            //   | searchRoster    | a portal session with Sign-In Type "Kiosk" that was revoked              |
            //   | searchRoster    | a forged session key that matches no Portal Session                      |
            //   | searchRoster    | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
            //   | kioskCheckIn    | no session                                                               |
            //   | kioskCheckIn    | a portal session with Sign-In Type "Kiosk" for a retired Kiosk Device    |
            //   | kioskCheckIn    | a portal session with Sign-In Type "Lead" (no kiosk scope)               |
            //   | kioskCheckOut   | a portal session with Sign-In Type "Kiosk" that expired 1 minute ago     |
            //   | kioskCheckOut   | a forged session key that matches no Portal Session                      |
            //   | kioskWalkIn     | a blank session                                                          |
            //   | kioskWalkIn     | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
            //   | kioskScanTicket | a portal session with Sign-In Type "Kiosk" that was revoked              |
            //   | kioskScanTicket | no session                                                               |
            //   | kioskEquipment  | a forged session key that matches no Portal Session                      |
            //   | kioskEquipment  | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
            // And the kiosk has the case's session
            // When the portal posts to portwood/v1/kiosk/the case's operation with that session and a valid body
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Kiosk service
            // And no record changed
        }
    );

    test.fixme(
        'A kiosk check-out past the daily limit is kept, capped, and left for approval @card:KSK-002',
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings with Kiosk On checked and Most Hours in a Day 12
            // And a Program "Food Bank" with Status "Active" and Who Approves Hours "Automatic"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And "Ava Reed" already has a Completed Assignment with 10 hours today
            // And "Ava Reed" is checked in on another "Sorter" shift at "North Warehouse" today, with Check-In Time 4 hours ago
            // And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
            // When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of that Assignment
            // Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Completed"
            // And the Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve
        }
    );
});
