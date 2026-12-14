# Acceptance scenarios for the Kiosk module (KSK).
# Contract: score/contracts/kiosk.yaml. Cards: score/tasks/ksk.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:ksk
Feature: Check-in kiosks and offline check-in
  A coordinator turns a shared tablet into a kiosk for one location. The kiosk link and its unlock
  code are shown once; Portwood keeps only digests. At the kiosk, people find their name, check in
  and out, sign any waiver they still need, walk up without a sign-up, scan event tickets, and borrow
  equipment. When the internet drops, the day's roster stays on the device and check-ins made
  offline are sent once each when it comes back.

  # ---------------------------------------------------------------------------
  # KSK-001: Devices part (PW_KioskDevicesService)
  # ---------------------------------------------------------------------------

  @card:KSK-001 @api @op:Kiosk.registerDevice @security
  Scenario: Register a kiosk and make its link and one-time unlock code
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Kiosk.registerDevice with:
      """json
      {
        "draft": {
          "name": "Front Desk Tablet",
          "locationId": "{Location North Warehouse}",
          "modes": ["Check-In", "Waivers", "Walk-Ins"]
        }
      }
      """
    Then the call succeeds and returns a KioskSetupResult with a deviceId, a kioskUrl, and an unlockCode
    And the kioskUrl carries the device key after "#"
    And one Kiosk Device (PW_Kiosk_Device__c) is saved with:
      | field                                    | value                             |
      | Kiosk Device Name                        | Front Desk Tablet                 |
      | Location (PW_Location__c)                | North Warehouse                   |
      | Modes (PW_Kiosk_Mode__c)                 | Check-In;Waivers;Walk-Ins         |
      | Active (PW_Active__c)                    | true                              |
      | Paired By (PW_Paired_By__c)              | Casey Coordinator                 |
      | Device Token Digest (PW_Device_Digest__c) | the SHA-256 digest of the device key |
      | Kiosk PIN Digest (PW_Unlock_Digest__c)   | the SHA-256 digest of the unlock code |
    And neither the device key nor the unlock code is stored in plain text on any record

  @card:KSK-001 @api @op:Kiosk.registerDevice @negative
  Scenario: Register device is refused when the setup is not complete
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | problem                                  |
      | the name is blank                        |
      | there is no locationId and no eventId    |
      | modes is empty                           |
      | modes holds "Sell Snacks"                |
    When "Casey Coordinator" calls Kiosk.registerDevice with a draft where the case's problem
    Then the call is refused with "PW_Error_Validation"
    And no Kiosk Device is saved

  @card:KSK-001 @api @op:Kiosk.registerDevice @negative @security
  Scenario: Register device runs in user mode
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Kiosk.registerDevice for "Back Door Tablet" at Location "North Warehouse"
    Then the call is refused
    And no Kiosk Device is saved

  @card:KSK-001 @api @op:Kiosk.registerDevice @bulk
  Scenario: Register device stays within budget with 200 kiosks on file
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 Kiosk Devices at Location "North Warehouse"
    When "Casey Coordinator" calls Kiosk.registerDevice for "Tablet 201" at Location "North Warehouse"
    Then the call uses at most 2 SOQL queries, 2 DML statements, and 500 ms of CPU

  @card:KSK-001 @api @op:Kiosk.listDevices @security
  Scenario: Registered kiosks
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Last Seen At 10 minutes ago
    And a Kiosk Device "Old Tablet" at Location "South Pantry" with Active false
    When "Casey Coordinator" calls Kiosk.listDevices
    Then the call succeeds and returns these KioskDeviceViews:
      | name              | locationName    | status  | lastUsedAt     |
      | Front Desk Tablet | North Warehouse | Active  | 10 minutes ago |
      | Old Tablet        | South Pantry    | Retired |                |
    And no KioskDeviceView holds a device key, an unlock code, or a digest

  @card:KSK-001 @api @op:Kiosk.retireDevice
  Scenario: Turn a kiosk off and revoke its sessions
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" that is unlocked with 2 open Portal Sessions with Sign-In Type "Kiosk"
    When "Casey Coordinator" calls Kiosk.retireDevice with the Id of Kiosk Device "Front Desk Tablet"
    Then the call succeeds and returns a KioskDeviceView with status "Retired"
    And Kiosk Device "Front Desk Tablet" has Active false
    And both of its Portal Sessions have Revoked checked

  @card:KSK-001 @api @op:Kiosk.retireDevice @negative
  Scenario: Retire device is refused for an Id that is not a kiosk
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Kiosk.retireDevice with the Id of a deleted Kiosk Device
    Then the call is refused with "PW_Error_Not_Found"

  @card:KSK-001 @api @op:Kiosk.unlockKiosk @public
  Scenario: Turn a tablet into a kiosk with its device key and unlock code; rate-limited
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Casey Coordinator" registered Kiosk Device "Front Desk Tablet" at Location "North Warehouse" and got its device key and unlock code
    And nobody is signed in to the portal
    When the tablet posts to portwood/v1/kiosk/unlockKiosk with:
      """json
      { "request": { "deviceKey": "{device key}", "unlockCode": "{unlock code}" } }
      """
    Then the answer is HTTP 200 with a KioskSessionInfo whose deviceName is "Front Desk Tablet" and locationName is "North Warehouse"
    And a Portal Session (PW_Portal_Session__c) is saved with Sign-In Type "Kiosk", Kiosk Device "Front Desk Tablet", and a Session Key Digest, not the session key
    And Kiosk Device "Front Desk Tablet" has Last Seen At now
    And the answer holds only the KioskSessionInfo fields

  @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
  Scenario: Unlock kiosk is refused: This kiosk is locked. Enter the unlock code
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
    When the tablet posts to portwood/v1/kiosk/unlockKiosk with the right device key and the unlock code "000000"
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Locked"
    And no Portal Session is saved

  @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
  Scenario: An unlock code works only once
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a registered Kiosk Device "Front Desk Tablet" that was already unlocked once with its unlock code
    And Kiosk Device "Front Desk Tablet" has Unlocked On set
    When a second tablet posts to portwood/v1/kiosk/unlockKiosk with the same device key and unlock code
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Locked"

  @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative
  Scenario: Unlock kiosk is refused: This kiosk was turned off. Ask a coordinator to set it up again
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
    And "Casey Coordinator" retired Kiosk Device "Front Desk Tablet"
    When the tablet posts to portwood/v1/kiosk/unlockKiosk with that device key and unlock code
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Retired"
    And no Portal Session is saved

  @card:KSK-001 @api @op:Kiosk.unlockKiosk @public @negative @security
  Scenario: Too many wrong unlock codes are refused
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a registered Kiosk Device "Front Desk Tablet" with its device key and unlock code
    And the Portwood Settings Kiosk Unlock Tries per Hour is 5
    And the tablet already sent 5 wrong unlock codes for that device key from the same IP this hour
    When the tablet posts to portwood/v1/kiosk/unlockKiosk with the right device key and the right unlock code
    Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
    And no Portal Session is saved
    And the Rate Limit Bucket holds a digest, not the device key or the IP

  # ---------------------------------------------------------------------------
  # KSK-002: Check-in part (PW_KioskCheckInService)
  # ---------------------------------------------------------------------------

  @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk
  Scenario: Find people on today's roster at this kiosk by name or QR code
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today at Location "South Pantry"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/searchRoster with:
      """json
      { "searchText": "Av" }
      """
    Then the answer is HTTP 200 with one KioskSearchResult
    And its displayName is "Ava R." and its shiftName is "Today Sort"
    And the answer has no email, phone, Contact Id, or full last name
    And "Avery Rhodes" at Location "South Pantry" is not in the answer

  @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk
  Scenario: Search roster finds a person by the QR code on their assignment
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText set to the QR code of "Ava Reed"'s Assignment
    Then the answer is HTTP 200 with one KioskSearchResult for "Ava R."

  @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk @negative
  Scenario: Search roster is refused for a blank search
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText ""
    Then the answer is HTTP 400 with label key "PW_Error_Validation"

  @card:KSK-002 @api @op:Kiosk.searchRoster @kiosk @bulk
  Scenario: Search roster stays within budget with 200 people on today's roster
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 volunteers named "Sam Test 1" to "Sam Test 200" with Assignments on Shift "Today Sort"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/searchRoster with searchText "Sam"
    Then the call uses at most 4 SOQL queries, 0 DML statements, and 800 ms of CPU

  @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk
  Scenario: Check someone in at the kiosk and list any waivers they must sign first
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
    And "Ava Reed" has no Waiver Signature for "Warehouse Waiver"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Id of "Ava Reed"'s Assignment
    Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Checked In" and displayName is "Ava R."
    And its waiversToSign lists "Warehouse Waiver" for "Ava Reed"
    And "Ava Reed"'s Assignment has Status "Checked In" and Check-In Time now
    And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with Old Status "Confirmed" and New Status "Checked In"

  @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk @negative
  Scenario: Kiosk check in is refused: That person isn't on today's list at this kiosk
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today at Location "South Pantry"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Id of "Avery Rhodes"'s Assignment
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Not_Here"
    And "Avery Rhodes"'s Assignment keeps Status "Confirmed"

  @card:KSK-002 @api @op:Kiosk.kioskCheckIn @kiosk @negative @security
  Scenario: Check-in at the kiosk is refused for an Id that is not an assignment
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckIn with the Contact Id of "Ava Reed" as the assignmentId
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Not_Here"

  @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk
  Scenario: Check someone out at the kiosk; hours come from the times
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In" and Check-In Time 3 hours ago
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
    Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Completed"
    And "Ava Reed"'s Assignment has Check-Out Time now and Hours 3.00
    And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with New Status "Completed"

  @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk
  Scenario: A kiosk check-out past the daily limit is kept, capped, and left for approval
    Given the default Portwood Settings with Kiosk On checked and Most Hours in a Day 12
    And a Program "Food Bank" with Status "Active" and Who Approves Hours "Automatic"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And "Ava Reed" already has a Completed Assignment with 10 hours today
    And "Ava Reed" is checked in on another "Sorter" shift at "North Warehouse" today, with Check-In Time 4 hours ago
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of that Assignment
    Then the answer is HTTP 200 with a KioskCheckInResult whose status is "Completed"
    And the Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve

  @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk
  Scenario: Check-out reminds the person to return borrowed equipment
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In"
    And "Ava Reed" has an Equipment Loan for Equipment "Safety Vest" with Status "Out" on that Assignment
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
    Then the KioskCheckInResult's equipmentDue lists "Safety Vest"

  @card:KSK-002 @api @op:Kiosk.kioskCheckOut @kiosk @negative
  Scenario: Kiosk check-out is refused for someone not checked in
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Confirmed"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskCheckOut with the Id of "Ava Reed"'s Assignment
    Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Checked_In"
    And "Ava Reed"'s Assignment has no Check-Out Time

  @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk
  Scenario: Register a walk-up at the kiosk; they sign the waiver next
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Walk-Ins" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskWalkIn with:
      """json
      {
        "request": {
          "shiftId": "{Shift Today Sort}",
          "firstName": "Wes",
          "lastName": "Walker",
          "email": "wes.walker@example.org",
          "emergencyContactName": "Wanda Walker",
          "emergencyContactPhone": "555-0142"
        }
      }
      """
    Then the answer is HTTP 200 with a KioskCheckInResult whose displayName is "Wes W."
    And its waiversToSign lists "Warehouse Waiver" for "Wes Walker"
    And a Contact "Wes Walker" is saved with Emergency Contact Name "Wanda Walker"
    And an Assignment on Shift "Today Sort" is saved for "Wes Walker" with Source "Kiosk"

  @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk
  Scenario: A walk-up who is already a Contact is matched, not duplicated
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Contact "Wes Walker" with Email "wes.walker@example.org"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskWalkIn for "Wes Walker" with email "wes.walker@example.org" on Shift "Today Sort"
    Then there is still exactly one Contact with Email "wes.walker@example.org"
    And the new Assignment is linked to that Contact

  @card:KSK-002 @api @op:Kiosk.kioskWalkIn @kiosk @negative @security
  Scenario: Kiosk walk-in is refused when the request does not fit this kiosk
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Shift "South Sort" today at Location "South Pantry"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    And these cases, each tried on its own:
      | request                                                | status | labelKey              |
      | a blank firstName for Shift "Today Sort"               | 400    | PW_Error_Validation   |
      | email "not-an-email" for Shift "Today Sort"            | 400    | PW_Error_Validation   |
      | a complete walk-up for Shift "South Sort"              | 400    | PW_Error_Ksk_Not_Here |
      | a complete walk-up whose shiftId is a Contact Id       | 400    | PW_Error_Ksk_Not_Here   |
    When the kiosk posts to portwood/v1/kiosk/kioskWalkIn with the case's request
    Then the answer is HTTP the case's status with label key the case's labelKey
    And no Contact or Assignment is saved

  @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk
  Scenario: Scan an event ticket at a kiosk in Tickets mode
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an Event "Spring Gala" at Location "North Warehouse" that starts in 1 hour with Status "Published"
    And a Registration for "Ava Reed" on Event "Spring Gala" with Status "Registered", Party Size 3, and QR Code "GALA-0001"
    And a Kiosk Device "Gala Door" for Event "Spring Gala" with Modes "Tickets" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with:
      """json
      { "ticketCode": "GALA-0001" }
      """
    Then the answer is HTTP 200 with a ScanResult whose outcome is "Admitted" and partySize is 3
    And the Registration has Status "Attended"
    And its Attendees (PW_Attendee__c) are checked in, as the staff ticket scan does

  @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk
  Scenario: A kiosk ticket scan reports what it found
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an Event "Spring Gala" with Status "Published" and an Event "Fall Fair" with Status "Published"
    And a Kiosk Device "Gala Door" for Event "Spring Gala" with Modes "Tickets" is unlocked with a kiosk session
    And these cases, each tried on its own:
      | ticket                                                                 | outcome         |
      | a Registration on "Spring Gala" with Status "Attended"                  | AlreadyAdmitted |
      | a Registration on "Fall Fair" with Status "Registered"                  | WrongEvent      |
      | a Registration on "Spring Gala" with Status "Cancelled"                 | Cancelled       |
      | a QR Code "NOPE-9999" that matches no Registration                      | NotFound        |
    And the case's ticket
    When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with that ticket's QR Code
    Then the answer is HTTP 200 with a ScanResult whose outcome is the case's outcome

  @card:KSK-002 @api @op:Kiosk.kioskScanTicket @kiosk @negative
  Scenario: Kiosk ticket scan is refused for a blank code
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Gala Door" with Modes "Tickets" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskScanTicket with ticketCode ""
    Then the answer is HTTP 400 with label key "PW_Error_Validation"

  @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk
  Scenario: Hand out or take back equipment
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an Equipment "Safety Vest" kept at Location "North Warehouse" with How Many 1
    And "Ava Reed"'s Assignment on Shift "Today Sort" has Status "Checked In"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskEquipment with:
      """json
      { "request": { "assignmentId": "{Ava Reed's Assignment}", "equipmentIds": ["{Equipment Safety Vest}"], "action": "CheckOut" } }
      """
    Then the answer is HTTP 200 with an EquipmentView for "Safety Vest" with available false and heldByName "Ava R."
    And an Equipment Loan (PW_Equipment_Loan__c) is saved with Item "Safety Vest", Borrowed By "Ava Reed", Assignment "Ava Reed"'s Assignment, Lent At now, and Status "Out"

  @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk
  Scenario: Returned equipment is available again
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has an Equipment Loan for Equipment "Safety Vest" with Status "Out" on her Assignment on Shift "Today Sort"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "Return" for "Safety Vest" and "Ava Reed"'s Assignment
    Then the EquipmentView for "Safety Vest" has available true
    And the Equipment Loan has Status "Returned" and Returned At now

  @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk @negative
  Scenario: Kiosk equipment is refused: That item is already checked out
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an Equipment "Safety Vest" kept at Location "North Warehouse" with How Many 1
    And a volunteer "Ben Ortiz" has an Equipment Loan for "Safety Vest" with Status "Out"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "CheckOut" for "Safety Vest" and "Ava Reed"'s Assignment
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Equipment_Out"
    And "Ava Reed" has no Equipment Loan

  @card:KSK-002 @api @op:Kiosk.kioskEquipment @kiosk @negative @security
  Scenario: Kiosk equipment is refused for an item kept at another location
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an Equipment "Pantry Cart" kept at Location "South Pantry"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/kioskEquipment with action "CheckOut" for "Pantry Cart" and "Ava Reed"'s Assignment
    Then the answer is HTTP 400 with label key "PW_Error_Ksk_Not_Here"
    And no Equipment Loan is saved

  @card:KSK-002 @api @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @kiosk @negative @security
  Scenario: Kiosk check in refuses a missing, expired, or forged session
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse"
    And these cases, each tried on its own:
      | operation       | session                                                                  |
      | searchRoster    | no session                                                               |
      | searchRoster    | a blank session                                                          |
      | searchRoster    | a portal session with Sign-In Type "Kiosk" that expired 1 minute ago     |
      | searchRoster    | a portal session with Sign-In Type "Kiosk" that was revoked              |
      | searchRoster    | a forged session key that matches no Portal Session                      |
      | searchRoster    | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
      | kioskCheckIn    | no session                                                               |
      | kioskCheckIn    | a portal session with Sign-In Type "Kiosk" for a retired Kiosk Device    |
      | kioskCheckIn    | a portal session with Sign-In Type "Lead" (no kiosk scope)               |
      | kioskCheckOut   | a portal session with Sign-In Type "Kiosk" that expired 1 minute ago     |
      | kioskCheckOut   | a forged session key that matches no Portal Session                      |
      | kioskWalkIn     | a blank session                                                          |
      | kioskWalkIn     | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
      | kioskScanTicket | a portal session with Sign-In Type "Kiosk" that was revoked              |
      | kioskScanTicket | no session                                                               |
      | kioskEquipment  | a forged session key that matches no Portal Session                      |
      | kioskEquipment  | a portal session with Sign-In Type "Magic Link" (no kiosk scope)         |
    And the kiosk has the case's session
    When the portal posts to portwood/v1/kiosk/the case's operation with that session and a valid body
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Kiosk service
    And no record changed

  # ---------------------------------------------------------------------------
  # KSK-003: Offline part (PW_KioskOfflineService)
  # ---------------------------------------------------------------------------

  @card:KSK-003 @api @op:Kiosk.getOfflineRoster @lead
  Scenario: Today's roster for a lead's device to cache, with emergency contacts
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Today Sort" has Lead Volunteer "Leo Lead"
    And "Ava Reed" has Emergency Contact Name "Al Reed" and Emergency Contact Phone "555-0110"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/getOfflineRoster with:
      """json
      { "shiftId": "{Shift Today Sort}" }
      """
    Then the answer is HTTP 200 with an OfflineRoster whose shiftName is "Today Sort", cachedAt is now, and expiresAt is the end of today in "America/Chicago"
    And its people list "Ava Reed" with status "Confirmed"
    And its emergencyContacts hold one EmergencyContact for "Ava Reed" with name "Al Reed" and phone "555-0110"

  @card:KSK-003 @api @op:Kiosk.getKioskOfflineRoster @kiosk
  Scenario: Today's rosters at the kiosk's place, for the kiosk to cache
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a Shift "South Sort" today at Location "South Pantry"
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And "Ava Reed" has Emergency Contact Name "Al Reed" and Emergency Contact Phone "555-0110"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Check-In"
    And "Front Desk Tablet" has an unlocked kiosk session
    When the kiosk posts to portwood/v1/kiosk/getKioskOfflineRoster with no inputs
    Then the answer is HTTP 200 with one OfflineRoster, for "Today Sort", that lists "Ava Reed"
    And no OfflineRoster is for "South Sort"
    And every OfflineRoster has an empty emergencyContacts list and expiresAt at the end of today in "America/Chicago"

  @card:KSK-003 @api @op:Kiosk.getOfflineRoster @lead @negative
  Scenario: Get offline roster is refused for a shift the lead does not lead
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And a Shift "South Sort" today at Location "South Pantry" with Lead Volunteer "Rita Other"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/getOfflineRoster with the Id of Shift "South Sort"
    Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Your_Shift"
    And no emergency contact is in the answer

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead
  Scenario: Replay check-ins made without signal, once each, in the order they happened
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Today Sort" has Lead Volunteer "Leo Lead"
    And a volunteer "Ben Ortiz" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with:
      """json
      {
        "actions": [
          { "assignmentId": "{Ava Reed's Assignment}", "action": "CheckOut", "at": "{1 hour ago}", "clientRef": "dev1-0003" },
          { "assignmentId": "{Ava Reed's Assignment}", "action": "CheckIn", "at": "{3 hours ago}", "clientRef": "dev1-0001" },
          { "assignmentId": "{Ben Ortiz's Assignment}", "action": "CheckIn", "at": "{2 hours ago}", "clientRef": "dev1-0002" }
        ]
      }
      """
    Then the answer is HTTP 200 with 3 RosterActionResults, none with an errorKey
    And "Ava Reed"'s Assignment has Check-In Time 3 hours ago, Check-Out Time 1 hour ago, Hours 2.00, and Status "Completed"
    And "Ben Ortiz"'s Assignment has Check-In Time 2 hours ago and Status "Checked In"
    And "Assignment Changed" events (PW_Assignment_Changed__e) are published in the order the actions happened
    And "Ava Reed"'s Assignment has Offline Actions Applied holding "dev1-0001" and "dev1-0003"

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @kiosk
  Scenario: A kiosk replays its offline check-ins
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    When the kiosk posts to portwood/v1/kiosk/syncOfflineActions with one CheckIn for "Ava Reed"'s Assignment at 10 minutes ago with clientRef "kiosk-0001"
    Then the answer is HTTP 200 with 1 RosterActionResult whose status is "Checked In"
    And "Ava Reed"'s Assignment has Check-In Time 10 minutes ago

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead
  Scenario: A replayed action with the same clientRef is applied once
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Today Sort" has Lead Volunteer "Leo Lead"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    And "Leo Lead" already synced a CheckIn for "Ava Reed"'s Assignment at 3 hours ago with clientRef "dev1-0001"
    When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with the same CheckIn and clientRef "dev1-0001" again
    Then the answer is HTTP 200 and the result for "dev1-0001" shows the Assignment as already "Checked In"
    And "Ava Reed"'s Assignment still has Check-In Time 3 hours ago
    And no new "Assignment Changed" event is published

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @negative
  Scenario: One offline action outside the lead's shifts fails alone
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Today Sort" has Lead Volunteer "Leo Lead"
    And a volunteer "Avery Rhodes" with an Assignment on a Shift "South Sort" today led by "Rita Other"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with a CheckIn for "Ava Reed"'s Assignment and a CheckIn for "Avery Rhodes"'s Assignment
    Then the result for "Ava Reed" has no errorKey and her Assignment has Status "Checked In"
    And the result for "Avery Rhodes" has errorKey "PW_Error_Hrs_Not_Your_Shift"
    And "Avery Rhodes"'s Assignment keeps Status "Confirmed"

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @negative
  Scenario: Sync offline actions is refused for more than 200 actions
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with 201 actions
    Then the answer is HTTP 400 with label key "PW_Error_Too_Many"
    And no Assignment changes

  @card:KSK-003 @api @op:Kiosk.syncOfflineActions @lead @bulk
  Scenario: Sync 200 offline actions in one call
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And "Leo Lead" leads a Shift "Big Sort" today with 200 Assignments with Status "Confirmed"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/kiosk/syncOfflineActions with a CheckIn for each of the 200 Assignments
    Then the call uses at most 5 SOQL queries, 2 DML statements, and 3000 ms of CPU
    And all 200 Assignments have Status "Checked In"

  @card:KSK-003 @api @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @kiosk @negative @security
  Scenario: Kiosk offline refuses a missing, expired, or forged session
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Today Sort" has Lead Volunteer "Leo Lead"
    And these cases, each tried on its own:
      | operation          | session                                                                |
      | getOfflineRoster   | no session                                                             |
      | getOfflineRoster   | a blank session                                                        |
      | getOfflineRoster   | a portal session with Sign-In Type "Lead" that expired 1 minute ago    |
      | getOfflineRoster   | a portal session with Sign-In Type "Lead" that was revoked             |
      | getOfflineRoster   | a forged session key that matches no Portal Session                    |
      | getOfflineRoster   | a portal session with Sign-In Type "Kiosk" (no lead scope)             |
      | syncOfflineActions | no session                                                             |
      | syncOfflineActions | a portal session with Sign-In Type "Kiosk" that was revoked            |
      | syncOfflineActions | a forged session key that matches no Portal Session                    |
      | syncOfflineActions | a portal session with Sign-In Type "Magic Link" (no lead or kiosk scope) |
    And the caller has the case's session
    When the portal posts to portwood/v1/kiosk/the case's operation with that session and a valid body for Shift "Today Sort"
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Kiosk service

  # ---------------------------------------------------------------------------
  # KSK-004: Set up a check-in kiosk (screen "kiosk-devices")
  # ---------------------------------------------------------------------------

  @card:KSK-004 @api @ui @op:Kiosk.listDevices @op:Kiosk.registerDevice @op:Kiosk.retireDevice
  Scenario: An admin registers a tablet and sees its code once
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" opens the Console at "#/kiosks", starts Set up a kiosk, names it "Front Desk Tablet", picks Location "North Warehouse", clicks the blue button through Publish, closes the code, and reopens "Front Desk Tablet"
    Then the setup showed the kiosk link and the unlock code once
    And the reopened kiosk shows no unlock code and no device key
    And one Kiosk Device "Front Desk Tablet" is saved with Active true

  @card:KSK-004 @api @ui @op:Kiosk.kioskCheckIn @negative @security
  Scenario: A retired kiosk can no longer check people in
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked with a kiosk session
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/kiosks", picks "Front Desk Tablet", clicks Turn off, and confirms
    Then the list shows "Front Desk Tablet" as turned off
    And the kiosk's next call to portwood/v1/kiosk/kioskCheckIn answers HTTP 401 with label key "PW_Error_Not_Authorized"

  @card:KSK-004 @ui @op:Kiosk.listDevices @op:Kiosk.registerDevice @op:Kiosk.retireDevice
  Scenario: Each kiosk shows when it was last used
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" with Last Seen At 10 minutes ago
    And a Kiosk Device "Back Door Tablet" that was never unlocked
    When "Casey Coordinator" opens the Console at "#/kiosks"
    Then "Front Desk Tablet" shows it was last used 10 minutes ago
    And "Back Door Tablet" shows it was never used

  @card:KSK-004 @ui @op:Kiosk.registerDevice @op:Kiosk.retireDevice @negative
  Scenario: The kiosk setup screen shows refusals in plain words on the step
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation      | labelKey            | message                                                  |
      | registerDevice | PW_Error_Validation | Something needs a fix. Check the answers marked in red.  |
      | retireDevice   | PW_Error_Not_Found  | We couldn't find that. It may have been removed.         |
    And Kiosk.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" runs the step on "#/kiosks" that calls the case's operation
    Then the step shows the case's message

  @card:KSK-004 @ui @op:Kiosk.listDevices @bulk @a11y
  Scenario: The kiosk list stays usable with 200 kiosks
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Kiosk.listDevices returns 200 kiosks
    When "Casey Coordinator" opens the Console at "#/kiosks"
    Then the list is paged, sorted, and every row is reachable by keyboard
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # KSK-005: Check in at the kiosk (portal page "kiosk-check-in")
  # ---------------------------------------------------------------------------

  @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
  Scenario: A volunteer finds their name and checks in
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" is unlocked on the tablet at "#/kiosk"
    When "Ava Reed" types "Ava" on the kiosk, taps "Ava R." for "Today Sort", and taps the blue button
    Then the kiosk says "Ava R." is checked in
    And "Ava Reed"'s Assignment has Status "Checked In"
    And the kiosk returns to the search screen with no name left on it

  @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
  Scenario: A walk-in signs the waiver and is added
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Waiver Template "Warehouse Waiver" required for Role "Sorter"
    And a Kiosk Device "Front Desk Tablet" at Location "North Warehouse" with Modes "Walk-Ins" is unlocked on the tablet at "#/kiosk"
    When a walk-up taps I'm new, enters "Wes Walker" for "Today Sort", signs "Warehouse Waiver" on the next step, and taps the blue button
    Then the kiosk says "Wes W." is added
    And a Contact "Wes Walker" with an Assignment on Shift "Today Sort" is saved
    And a Waiver Signature for "Warehouse Waiver" is saved for "Wes Walker"

  @card:KSK-005 @api @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @public @negative
  Scenario: A retired kiosk cannot be unlocked
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" that "Casey Coordinator" retired
    When someone opens the kiosk link for "Front Desk Tablet" at "#/kiosk" and enters its unlock code
    Then the kiosk shows "This kiosk was turned off. Ask a coordinator to set it up again."
    And no Portal Session is saved

  @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @negative @security
  Scenario: The kiosk shows refusals in plain words on the step
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation    | labelKey                | message                                                             |
      | unlockKiosk  | PW_Error_Ksk_Locked     | This kiosk is locked. Enter the unlock code.                        |
      | unlockKiosk  | PW_Error_Rate_Limited   | Too many tries. Wait a few minutes, then try again.                 |
      | kioskCheckIn | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access.  |
      | searchRoster | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.             |
    And Kiosk.the case's operation is set to fail with the case's labelKey
    When someone uses the step at "#/kiosk" that calls the case's operation
    Then the step shows the case's message

  @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk
  Scenario: A kiosk with no session shows the unlock screen
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the tablet has no kiosk session
    When someone opens the portal at "#/kiosk"
    Then the page shows the unlock screen
    And no signed-in kiosk operation was called
    And the unlock request sent no session field

  @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @security
  Scenario: A 401 answer at the kiosk clears the session
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" is unlocked on the tablet at "#/kiosk"
    And its Portal Session is revoked
    When someone searches for "Ava" on the kiosk
    Then the stored kiosk session is cleared and the unlock screen shows
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:KSK-005 @ui @op:Kiosk.kioskCheckIn @op:Kiosk.kioskCheckOut @op:Kiosk.kioskEquipment @op:Kiosk.kioskScanTicket @op:Kiosk.kioskWalkIn @op:Kiosk.searchRoster @op:Kiosk.unlockKiosk @kiosk @a11y
  Scenario: The kiosk works on a small screen and by keyboard
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Kiosk Device "Front Desk Tablet" is unlocked on the tablet at "#/kiosk"
    When someone uses the kiosk at 320 px wide with the browser zoomed to 200% using only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:KSK-005 @ui @op:Kiosk.searchRoster @kiosk @bulk @a11y
  Scenario: The kiosk search list stays usable with 200 matches
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Kiosk.searchRoster returns 200 results
    When someone searches on the kiosk at "#/kiosk"
    Then the list is paged, sorted by name, and every row is reachable by keyboard

  # ---------------------------------------------------------------------------
  # KSK-006: Keep checking in when the internet drops (portal page "kiosk-offline")
  # ---------------------------------------------------------------------------

  @card:KSK-006 @api @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
  Scenario: Check-ins made offline are sent when back online
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked who leads Shift "Today Sort"
    And "Leo Lead" is signed in to the portal lead tools and opened "#/lead/offline" for "Today Sort" while online
    When the device goes offline, "Leo Lead" checks in "Ava Reed", and the device comes back online
    Then the page showed "Ava Reed" as checked in while offline, marked as waiting to send
    And after reconnecting "Ava Reed"'s Assignment has Status "Checked In" with the Check-In Time from when the offline check-in was made
    And the page no longer shows anything waiting to send

  @card:KSK-006 @api @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
  Scenario: A check-in sent twice is counted once
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Leo Lead" checked in "Ava Reed" offline at "#/lead/offline"
    When the device reconnects and the same offline check-in is sent twice
    Then "Ava Reed"'s Assignment has one Check-In Time
    And exactly one "Assignment Changed" event was published for that check-in

  @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
  Scenario: The offline roster expires at the end of the day
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Leo Lead" cached the roster for "Today Sort" at "#/lead/offline" today
    When "Leo Lead" opens "#/lead/offline" after midnight in Location "North Warehouse"'s time zone with the device offline
    Then the page says the saved roster is out of date and shows no names or emergency contacts
    And the cached roster is removed from the device

  @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @negative @security
  Scenario: The offline page shows refusals in plain words on the step
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation          | labelKey                    | message                                                             |
      | getOfflineRoster   | PW_Error_Not_Authorized     | You can't do that. Sign in again, or ask a coordinator for access.  |
      | getOfflineRoster   | PW_Error_Hrs_Not_Your_Shift | You can only do this for shifts you lead.                           |
      | syncOfflineActions | PW_Error_Too_Many           | That is too many at once. Pick 200 or fewer and try again.          |
    And Kiosk.the case's operation is set to fail with the case's labelKey
    When "Leo Lead" uses the step at "#/lead/offline" that calls the case's operation
    Then the step shows the case's message

  @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead
  Scenario: The offline page sends a signed-out person to Sign in
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/lead/offline"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @security
  Scenario: A 401 answer on the offline page clears the session
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Leo Lead" is signed in to the portal lead tools
    And his Portal Session is revoked
    When "Leo Lead" opens the portal at "#/lead/offline"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:KSK-006 @ui @op:Kiosk.getOfflineRoster @op:Kiosk.syncOfflineActions @lead @a11y
  Scenario: The offline page works on a small screen and by keyboard
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Leo Lead" is signed in to the portal lead tools
    When "Leo Lead" opens "#/lead/offline" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:KSK-006 @ui @op:Kiosk.syncOfflineActions @lead @bulk @a11y
  Scenario: The offline sync results stay usable with 200 actions
    Given the default Portwood Settings with Kiosk On checked
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Location "South Pantry" with Time Zone "America/Chicago"
    And a Shift "Today Sort" for Role "Sorter" at Location "North Warehouse" that starts in 30 minutes and ends in 4 hours
    And a volunteer "Ava Reed" with an Assignment on Shift "Today Sort" with Status "Confirmed"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Kiosk.syncOfflineActions returns 200 RosterActionResults
    When "Leo Lead" reconnects at "#/lead/offline"
    Then the results list is paged and every row is reachable by keyboard

  # ---------------------------------------------------------------------------------------------
  # KSK-008 Kiosk service: offline check-out hours follow the online rules (A22)
  # ---------------------------------------------------------------------------------------------

  @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk
  Scenario: An offline check-out sets hours and Hours Status like an online one
    Given the program "Food Rescue" has Who Approves Hours "Coordinator"
    And Ana checked in offline at 9:00 and out offline at 12:30 on the kiosk at "Main Warehouse" today
    When the kiosk replays its offline actions
    Then Ana's Assignment has Hours 3.50 and Hours Status "Pending"
    And with Who Approves Hours "Automatic", the same replay gives Hours Status "Approved"

  @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk @negative
  Scenario: An offline check-out past the daily limit is kept, capped, and left for approval
    Given Portwood Settings has Most Hours in a Day 12, the default
    And the program "Food Rescue" has Who Approves Hours "Automatic"
    And Ben already has 10 hours today, and checked out offline after a 4-hour shift
    And Ana checked out offline after a 3-hour shift
    When the kiosk replays both offline check-outs
    Then both rows are done
    And Ben's Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve
    And Ana's Assignment has Hours 3.00 and Hours Status "Approved"

  @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk @bulk
  Scenario: Replay 200 offline check-outs in one call
    Given 200 people checked in and out offline on the kiosk at "Main Warehouse" today
    When the kiosk replays all 400 offline actions in two calls of 200
    Then all 200 Assignments have Hours and Hours Status set
    And each call stays within 5 SOQL queries, 2 DML statements, and 3000 ms of CPU
