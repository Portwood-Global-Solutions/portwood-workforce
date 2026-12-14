@module:hrs
Feature: Hours
  Day-of work and hours: check people in and out, mark no-shows, add walk-ins, close out a shift,
  check yourself in with a QR code, log and approve hours, and keep each person's totals up to date.

  # ---------------------------------------------------------------------------
  # HRS-001 Hours service: roster
  # ---------------------------------------------------------------------------

  @card:HRS-001 @api @op:Hours.applyRosterActions
  Scenario: Staff check people in, out, or mark no-shows on a roster
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 at the Location "Main Warehouse"
      """
      Shift = PW_Shift__c (PW_Start__c, PW_End__c, PW_Capacity__c = 3, PW_Location__c)
      Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c)
      Location = PW_Location__c (PW_Time_Zone__c = America/Chicago)
      """
    And Confirmed Assignments on the shift for "Ana Ruiz", "Ben Cole", and "Dee Shah"
    And Ana is already Checked In at 9:00 today
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator sends these roster actions at 12:00 today:
      | person   | action   | at    |
      | Ben Cole | CheckIn  | 9:05  |
      | Ana Ruiz | CheckOut | 12:00 |
      | Dee Shah | NoShow   |       |
    Then Ben's Assignment has Status "Checked In" and Check-In Time 9:05 today
    And Ana's Assignment has Status "Completed", Check-Out Time 12:00 today, and Hours 3.00
    And Dee's Assignment has Status "No Show"
    And the answer has one result per action, each with no errorKey
    And one PW_Assignment_Changed__e event is published per Assignment with New Status "Checked In", "Completed", and "No Show"
    And Waitlist.promoteNext is queued to fill the spot Dee left open on the shift
    And the call stays within 5 SOQL queries and 2 DML statements

  @card:HRS-001 @api @op:Hours.applyRosterActions @negative
  Scenario: Apply roster actions is refused: Check this person in before you check them out
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
    And a Confirmed Assignment on the shift for "Ben Cole" who has not been checked in
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator sends a CheckOut action for Ben at 12:00 today
    Then the result for Ben has errorKey "PW_Error_Hrs_Not_Checked_In"
    And Ben's Assignment still has Status "Confirmed" and no Check-Out Time
    And no PW_Assignment_Changed__e event is published for Ben

  @card:HRS-001 @api @op:Hours.applyRosterActions @negative
  Scenario: Apply roster actions is refused: This shift isn't today
    Given a Shift "Sunday Pantry" tomorrow from 9:00 to 12:00
    And a Confirmed Assignment on the shift for "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator sends a CheckIn action for Ana today
    Then the result for Ana has errorKey "PW_Error_Hrs_Shift_Not_Today"
    And Ana's Assignment still has Status "Confirmed" and no Check-In Time

  @card:HRS-001 @api @op:Hours.applyRosterActions @negative
  Scenario: Apply roster actions is refused for more than 200 actions
    Given a Shift today with 201 Confirmed Assignments
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator sends 201 CheckIn actions in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Assignment changes

  @card:HRS-001 @api @op:Hours.applyRosterActions @negative @security
  Scenario: Roster actions change nothing for a user without a Portwood permission set
    Given a Shift today with a Confirmed Assignment for "Ana Ruiz"
    And a user with no Portwood permission set
    When that user sends a CheckIn action for Ana
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And Ana's Assignment still has Status "Confirmed"
    And no PW_Assignment_Changed__e event is published

  @card:HRS-001 @api @op:Hours.applyRosterActions @bulk
  Scenario: Staff apply 200 roster actions in one call
    Given a Shift "Warehouse Blitz" today from 8:00 to 16:00 with 200 People Needed
    And 200 Confirmed Assignments on the shift, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator sends 200 CheckIn actions in one call
    Then all 200 Assignments have Status "Checked In"
    And 200 PW_Assignment_Changed__e events are published
    And the call stays within 5 SOQL queries, 2 DML statements, and 2000 ms of CPU

  @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead
  Scenario: A shift lead checks people in, out, or marks no-shows on a shift they lead
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 whose Lead Volunteer is "Lee Grant"
      """
      Shift.PW_Lead_Contact__c = Lee Grant's Contact
      Lee's session = PW_Portal_Session__c (PW_Mode__c = Lead)
      """
    And Confirmed Assignments on the shift for "Ana Ruiz" and "Ben Cole"
    And Lee is signed in with lead tools
    When Lee sends a CheckIn action for Ana and a NoShow action for Ben at 9:40 today
    Then Ana's Assignment has Status "Checked In" and Check-In Time 9:40 today
    And Ben's Assignment has Status "No Show"
    And two PW_Assignment_Changed__e events are published
    And the call stays within 6 SOQL queries and 2 DML statements

  @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead @negative @security
  Scenario: A shift lead cannot check people in on a shift they do not lead
    Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
    And a Confirmed Assignment on that shift for "Ana Ruiz"
    And "Lee Grant" is signed in with lead tools and leads a different shift
    When Lee sends a CheckIn action for Ana's Assignment
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead @bulk
  Scenario: A shift lead applies 200 roster actions in one call
    Given a Shift "Warehouse Blitz" today with 200 Confirmed Assignments whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools
    When Lee sends 200 CheckIn actions in one call
    Then all 200 Assignments have Status "Checked In"
    And the call stays within 6 SOQL queries, 2 DML statements, and 2000 ms of CPU

  @card:HRS-001 @api @op:Hours.addWalkIn
  Scenario: Staff add a walk-in to a shift; an existing Contact is matched by email or name and phone
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
    And a Contact "Rosa Diaz" with email "rosa.diaz@example.org" and a current Waiver Signature
    And a Contact "Sam Lee" with phone "555-0142" and no Waiver Signature
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator adds these walk-ins to the shift, one call each:
      | firstName | lastName | email                 | phone    |
      | Rosa      | Diaz     | rosa.diaz@example.org |          |
      | Sam       | Lee      |                       | 555-0142 |
      | Tia       | Moss     | tia.moss@example.org  |          |
    Then Rosa's answer has matchedExisting true, her own contactId, and waiverNeeded false
    And Sam's answer has matchedExisting true, his own contactId, and waiverNeeded true
    And Tia's answer has matchedExisting false and a new Contact "Tia Moss" exists with email "tia.moss@example.org"
    And each of the three has an Assignment on the shift with Status "Checked In" and Source "Walk-In"
    And no duplicate Contact is created for Rosa or Sam

  @card:HRS-001 @api @op:Hours.addWalkIn @negative
  Scenario: A walk-in with no last name is refused
    Given a Shift "Saturday Food Sort" today
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator adds a walk-in with first name "Tia" and a blank last name
    Then the call is refused with "PW_Error_Validation"
    And no Contact or Assignment is created

  @card:HRS-001 @api @op:Hours.addLedWalkIn @lead
  Scenario: A shift lead adds a walk-in to a shift they lead
    Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools
    When Lee adds a walk-in "Tia Moss" with email "tia.moss@example.org" to the shift
    Then a Contact "Tia Moss" exists with email "tia.moss@example.org"
    And Tia has an Assignment on the shift with Status "Checked In" and Source "Walk-In"
    And the answer has matchedExisting false and waiverNeeded true
    And the call stays within 10 SOQL queries and 4 DML statements

  @card:HRS-001 @api @op:Hours.addLedWalkIn @lead @negative @security
  Scenario: A shift lead cannot add a walk-in to a shift they do not lead
    Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
    And "Lee Grant" is signed in with lead tools
    When Lee adds a walk-in "Tia Moss" to the Sunday Pantry shift
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
    And no Contact or Assignment is created

  @card:HRS-001 @api @op:Hours.addLedWalkIn @lead @negative
  Scenario: A shift lead cannot add a walk-in to a shift that is not today
    Given a Shift "Saturday Food Sort" tomorrow whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools
    When Lee adds a walk-in "Tia Moss" to the shift
    Then the call is refused with "PW_Error_Hrs_Shift_Not_Today"
    And no Contact or Assignment is created

  @card:HRS-001 @api @op:Hours.closeOutShift
  Scenario: Staff close out a shift - who came, who left early, no-shows - and queue thank-you emails
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
    And Checked In Assignments for "Ana Ruiz" and "Ben Cole" from 9:00, and a Confirmed Assignment for "Dee Shah"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator closes out the shift with:
      | attended    | Ana Ruiz, Ben Cole                       |
      | left early  | Ben Cole at 11:00                        |
      | no-shows    | Dee Shah                                 |
      | thank-you   | Thanks for sorting 2 tons of food today! |
    Then Ana's Assignment has Status "Completed" and Hours 3.00
    And Ben's Assignment has Status "Completed", Left Early checked, and Hours 2.00
    And Dee's Assignment has Status "No Show"
    And the Shift has Status "Completed"
    And the answer has completed 2, noShows 1, hoursRecorded 5.00, and thankYousQueued 2
    And a Message with Template "PW_Thank_You" and Status "Queued" exists for Ana and for Ben, and none for Dee
    And a PW_Assignment_Changed__e event is published for each of the three Assignments
    And the call stays within 6 SOQL queries and 4 DML statements

  @card:HRS-001 @api @op:Hours.closeOutShift @negative
  Scenario: Closing out a shift that was removed is refused
    Given a Shift that has been deleted
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator closes out that shift
    Then the call is refused with "PW_Error_Not_Found"
    And no Message is queued

  @card:HRS-001 @api @op:Hours.closeOutLedShift @lead
  Scenario: A shift lead closes out a shift they lead
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 whose Lead Volunteer is "Lee Grant"
    And Checked In Assignments for "Ana Ruiz" and "Ben Cole", and a Confirmed Assignment for "Dee Shah"
    And Lee is signed in with lead tools
    When Lee closes out the shift with Ana and Ben attended and Dee a no-show
    Then Ana's and Ben's Assignments have Status "Completed" and Hours 3.00
    And Dee's Assignment has Status "No Show"
    And the Shift has Status "Completed"
    And a Message with Template "PW_Thank_You" and Status "Queued" exists for Ana and for Ben
    And the call stays within 7 SOQL queries and 4 DML statements

  @card:HRS-001 @api @op:Hours.closeOutLedShift @lead @negative @security
  Scenario: A shift lead cannot close out a shift they do not lead
    Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
    And "Lee Grant" is signed in with lead tools
    When Lee closes out the Sunday Pantry shift
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
    And the Shift's Status does not change

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest
  Scenario: The signed-in person checks in by scanning the shift's QR code, inside the geofence when one is set
    Given the Location "Main Warehouse" with a Map Point and a Check-In Distance of 150 meters
      """
      Location.PW_Geolocation__c, Location.PW_Geofence_Meters__c = 150
      Shift.PW_Check_In_Ref__c = "SORT-7Q2X"
      """
    And a Shift "Saturday Food Sort" today from 9:00 to 12:00 at Main Warehouse with Check-In Code "SORT-7Q2X"
    And a Confirmed Assignment on the shift for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana checks in at 8:55 with code "SORT-7Q2X" from a point 40 meters from Main Warehouse
    Then Ana's Assignment has Status "Checked In" and Check-In Time 8:55 today
    And the answer has status "Checked In" and checkedInAt 8:55 today
    And a PW_Assignment_Changed__e event is published with New Status "Checked In"
    And the call stays within 5 SOQL queries and 3 DML statements

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
  Scenario: Self check-in twice answers that the person is already checked in
    Given a Shift today with Check-In Code "SORT-7Q2X" and an Assignment for "Ana Ruiz" already Checked In at 8:55
    And Ana is signed in to the portal
    When Ana checks in again with code "SORT-7Q2X" at 9:10
    Then the call is refused with "PW_Error_Hrs_Already_Checked_In" and status 400
    And Ana's Check-In Time is still 8:55 today

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
  Scenario: Self check-in with a latitude but no longitude is refused
    Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana checks in with code "SORT-7Q2X", latitude 41.88, and no longitude
    Then the call is refused with "PW_Error_Validation" and status 400
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
  Scenario: Self check-in with a wrong code is refused
    Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana checks in with code "WRONG-000"
    Then the call is refused with "PW_Error_Hrs_Bad_Code" and status 400
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
  Scenario: Self check-in outside the check-in distance is refused
    Given a Shift today at a Location with a Check-In Distance of 150 meters, Check-In Code "SORT-7Q2X", and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana checks in with code "SORT-7Q2X" from a point 2 kilometers away
    Then the call is refused with "PW_Error_Hrs_Too_Far" and status 400
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative @security
  Scenario: Self check-in is rate limited after too many tries
    Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal
    And Portwood Settings has Self Check-In Tries per Hour 10, the default
    And Ana has already used up those 10 tries for her email and IP address in the current hour
    When Ana checks in with code "SORT-7Q2X"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative @security
  Scenario: Self check-in on a shift the person is not on is refused
    Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ben Cole" only
    And "Ana Ruiz" is signed in to the portal and has no Assignment on that shift
    When Ana checks in with code "SORT-7Q2X"
    Then the call is refused with "PW_Error_Hrs_Bad_Code" and Ana stays signed in
    And no Assignment is created for Ana
    And Ben's Assignment still has Status "Confirmed"

  @card:HRS-001 @api @op:Hours.applyLedRosterActions @op:Hours.addLedWalkIn @op:Hours.closeOutLedShift @op:Hours.selfCheckIn @guest @lead @negative @security
  Scenario: Hours roster refuses a missing, expired, or forged session
    Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant", with a Confirmed Assignment for "Ana Ruiz"
    And these sessions:
      | session                            |
      | no session                         |
      | a blank session                    |
      | an expired session                 |
      | a revoked session                  |
      | a forged session                   |
      | Ana's session without the lead scope |
    When each lead roster operation and self check-in is called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check
    And no Assignment, Contact, Shift, or Message changes
    But self check-in with Lee's lead session (no self scope) also answers status 401

  # ---------------------------------------------------------------------------
  # HRS-002 Hours service: entry
  # ---------------------------------------------------------------------------

  @card:HRS-002 @api @op:Hours.logHours
  Scenario: Staff log hours for one person
    Given a volunteer "Ana Ruiz" with 10.00 Lifetime Hours
    And a Program "Food Pantry" with Who Approves Hours "Coordinator"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator logs 2.5 hours for Ana on yesterday's date in Food Pantry with "Sorted donations at the back dock"
      """
      request = { contactIds: [<Ana>], entries: [{ programId: <Food Pantry>, entryDate: <yesterday>, hours: 2.5, description: "Sorted donations at the back dock" }] }
      """
    Then a Time Entry exists for Ana with Date yesterday, Hours 2.50, Program "Food Pantry", What Was Done "Sorted donations at the back dock"
      """
      Time Entry = PW_Time_Entry__c (PW_Contact__c, PW_Date__c, PW_Hours__c, PW_Program__c, PW_Description__c, PW_Status__c)
      """
    And the Time Entry has Status "Approved", Approved By the coordinator, and Approved On today, because staff logged it
    And Ana's Lifetime Hours is 12.50
    And the answer lists that line with source "TimeEntry" and status "Approved"
    And the call stays within 8 SOQL queries and 2 DML statements

  @card:HRS-002 @api @op:Hours.logHours @negative
  Scenario: Log hours is refused: That is more hours than fit in one day
    Given a volunteer "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    And Portwood Settings has Most Hours in a Day 12, the default
    When the coordinator logs 13 hours for Ana on yesterday's date
    Then the call is refused with "PW_Error_Hrs_Hours_Too_High"
    And no Time Entry is created

  @card:HRS-002 @api @op:Hours.logHours @negative @security
  Scenario: Logging hours changes nothing for a user without a Portwood permission set
    Given a volunteer "Ana Ruiz"
    And a user with no Portwood permission set
    When that user logs 2 hours for Ana on yesterday's date
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Time Entry is created

  @card:HRS-002 @api @op:Hours.submitTimeEntry @guest
  Scenario: The signed-in person submits off-site hours for approval
    Given a Program "Youth Mentoring" with Who Approves Hours "Coordinator"
    And Ana is signed in to the portal
    When Ana submits 2 hours for yesterday in Youth Mentoring with "Phone mentoring call"
    Then a Time Entry exists for Ana with Hours 2.00, Date yesterday, Program "Youth Mentoring", and Status "Pending"
    And the answer has source "TimeEntry", status "Pending", and Ana's contactId
    And Ana's Lifetime Hours do not change until the entry is approved
    And the call stays within 3 SOQL queries and 1 DML statement

  @card:HRS-002 @api @op:Hours.submitTimeEntry @guest @negative @security
  Scenario: Submitting hours against another person's placement is refused
    Given a Placement for "Ben Cole"
    And "Ana Ruiz" is signed in to the portal
    When Ana submits 2 hours for yesterday against Ben's Placement
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And no Time Entry is created

  @card:HRS-002 @api @op:Hours.listMyHours @guest
  Scenario: The signed-in person's hours lines and their approval status
    Given "Ana Ruiz" has a Completed Assignment 10 days ago with Hours 3.00 and Hours Status "Approved"
    And Ana has a Time Entry 5 days ago for 2.00 hours with Status "Pending"
    And Ana has a Time Entry 3 days ago for 1.00 hour with Status "Rejected"
    And "Ben Cole" has a Time Entry 4 days ago for 6.00 hours
    And Ana is signed in to the portal
    When Ana asks for her hours for the last 30 days
    Then the answer lists 3 lines, newest first
    And the lines are source "TimeEntry" status "Rejected" 1.00 (3 days ago), source "TimeEntry" status "Pending" 2.00 (5 days ago), and source "Shift" status "Approved" 3.00 (10 days ago)
    And no line belongs to Ben

  @card:HRS-002 @api @op:Hours.listMyHours @guest @negative
  Scenario: My hours with an end date before the start date is refused
    Given Ana is signed in to the portal
    When Ana asks for her hours from today to 30 days ago
    Then the call is refused with "PW_Error_Validation" and status 400

  @card:HRS-002 @api @op:Hours.getMyHoursTotals @guest
  Scenario: The signed-in person's totals and the value of their time (My Dashboard, hours statement)
    Given Portwood Settings has Value of an Hour 34.79
      """
      PW_Settings__mdt.Default.PW_Volunteer_Hour_Value__c = 34.79
      """
    And "Ana Ruiz" has Hours This Year 12.00, Lifetime Hours 40.00, Shifts Completed 9, No-Shows 1, First Service Date 2 years ago, and Last Shift Date 3 days ago
    And Ana is signed in to the portal
    When Ana opens her totals
    Then the answer has hoursThisYear 12.00, lifetimeHours 40.00, shiftsCompleted 9, and noShows 1
    And valueOfTime is 1391.60 (40.00 hours times 34.79)
    And firstServedOn is 2 years ago and lastServedOn is 3 days ago
    And the answer is about Ana only, whatever Id is sent

  @card:HRS-002 @api @op:Hours.getHoursTotals
  Scenario: Totals for people (Volunteer 360 header, volunteer summary card)
    Given "Ana Ruiz" with Hours This Year 12.00 and Lifetime Hours 40.00
    And "Ben Cole" with Hours This Year 0 and Lifetime Hours 0
    And Portwood Settings has Value of an Hour 34.79
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for totals for Ana and Ben
    Then the answer has two entries in the same order
    And Ana's entry has hoursThisYear 12.00, lifetimeHours 40.00, and valueOfTime 1391.60
    And Ben's entry has hoursThisYear 0, lifetimeHours 0, valueOfTime 0, and no firstServedOn

  @card:HRS-002 @api @op:Hours.getHoursTotals @negative
  Scenario: Totals for more than 200 people are refused
    Given 201 Contacts
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for totals for all 201
    Then the call is refused with "PW_Error_Too_Many"

  @card:HRS-002 @api @op:Hours.getHoursTotals @bulk
  Scenario: Totals for 200 people in one call
    Given 200 Contacts with rolled-up hours, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for totals for all 200
    Then the answer has 200 entries
    And the call stays within 4 SOQL queries, 0 DML statements, and 500 ms of CPU

  @card:HRS-002 @api @op:Hours.recalculateTotals @system
  Scenario: Nightly and on demand, roll hours from Assignments and Time Entries up to each Contact
    Given the year starts in January
    And "Ana Ruiz" has Completed Assignments with Hours Status "Approved": 3.00 hours on a day earlier this year and 4.00 hours on a day last year
    And Ana has an Approved Time Entry for 2.00 hours earlier this year and a Pending Time Entry for 6.00 hours earlier this year
    And Ana has one Assignment with Status "No Show" earlier this year
    And Ana's rolled-up fields are all blank
    When the totals are recalculated for Ana
    Then Ana's Lifetime Hours is 9.00 and Hours This Year is 5.00
    And Ana's Shifts Completed is 2 and No-Shows is 1
    And Ana's First Service Date is the day of last year's shift and Last Shift Date is the day of this year's shift
      """
      Contact.PW_Lifetime_Hours__c, PW_Hours_This_Year__c, PW_Shifts_Completed__c,
      PW_No_Show_Count__c, PW_First_Service_Date__c, PW_Last_Shift_Date__c
      """
    And the Pending 6.00 hours are not counted
    And the answer is 1, the number of Contacts updated

  @card:HRS-002 @api @op:Hours.recalculateTotals @system @bulk
  Scenario: Recalculate totals for 200 people in one call
    Given 200 Contacts, each with 3 Completed Assignments and 2 Approved Time Entries, made by the factory
    When the totals are recalculated for all 200
    Then each Contact's Lifetime Hours equals the sum of their approved hours
    And the answer is 200
    And the call stays within 4 SOQL queries, 1 DML statement, and 5000 ms of CPU

  @card:HRS-002 @api @op:Hours.recalculateTotals @system @bulk
  Scenario: The nightly hours rollup job updates 200 people in one batch
    Given 200 Contacts with approved hours whose rolled-up fields are out of date
    When PW_HoursRollupJob runs one batch of 200
    Then every one of the 200 Contacts has up-to-date Lifetime Hours and Hours This Year
    And the batch stays within the budget of recalculateTotals: 4 SOQL queries and 1 DML statement

  @card:HRS-002 @api @op:Hours.submitTimeEntry @op:Hours.listMyHours @op:Hours.getMyHoursTotals @guest @negative @security
  Scenario: Hours entry refuses a missing, expired, or forged session
    Given these sessions:
      | session                                |
      | no session                             |
      | a blank session                        |
      | an expired session                     |
      | a revoked session                      |
      | a forged session                       |
      | a lead-only session without the self scope |
    When submitTimeEntry, listMyHours, and getMyHoursTotals are each called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check
    And no Time Entry is created

  # ---------------------------------------------------------------------------
  # HRS-003 Hours service: approval
  # ---------------------------------------------------------------------------

  @card:HRS-003 @api @op:Hours.listHoursForApproval
  Scenario: Hours waiting for staff approval, with lines that look wrong flagged
    Given a Shift "Saturday Food Sort" 2 days ago from 9:00 to 12:00 in the Program "Food Pantry"
    And Completed Assignments on it with Hours Status "Pending": "Ana Ruiz" 3.00 hours and "Ben Cole" 9.00 hours
    And a Pending Time Entry for "Dee Shah" for 2.00 hours yesterday in Food Pantry
    And an Approved Time Entry for "Eli Stone" yesterday in Food Pantry
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator lists hours waiting for approval in Food Pantry for the last 7 days
    Then the answer has 3 items: Ana, Ben, and Dee
    And Ana's item has source "Shift", hours 3.00, expectedHours 3.00, and flagged false
    And Ben's item has hours 9.00, expectedHours 3.00, flagged true, and flagReason "PW_Hrs_Flag_Longer_Than_Shift"
    And Dee's item has source "TimeEntry" and no expectedHours
    And Eli's approved entry is not listed
    And the call stays within 4 SOQL queries and 0 DML statements

  @card:HRS-003 @api @op:Hours.listHoursForApproval @negative
  Scenario: The approval list with an end date before the start date is refused
    Given a coordinator with the PW_Coordinator permission set group
    When the coordinator lists hours waiting for approval from today to 7 days ago
    Then the call is refused with "PW_Error_Validation"

  @card:HRS-003 @api @op:Hours.listHoursForApproval @negative @security
  Scenario: The approval list is empty for a user without a Portwood permission set
    Given 5 Pending Time Entries
    And a user with no Portwood permission set
    When that user lists hours waiting for approval
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Time Entry changes

  @card:HRS-003 @api @op:Hours.listHoursForApproval @bulk
  Scenario: The approval list stays within budget with 200 waiting lines
    Given 100 Completed Assignments with Hours Status "Pending" and 100 Pending Time Entries, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator lists all hours waiting for approval
    Then the answer has 200 items
    And the call stays within 4 SOQL queries and 1500 ms of CPU

  @card:HRS-003 @api @op:Hours.decideHours
  Scenario: Approve or reject hours (staff or Flow); approval updates totals and may earn milestones
    Given "Ana Ruiz" has 9.00 Lifetime Hours and a Milestone "10 Hours" exists
    And Ana has a Completed Assignment with Hours 3.00 and Hours Status "Pending"
    And "Ben Cole" has a Pending Time Entry for 6.00 hours
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator approves Ana's Assignment hours and rejects Ben's Time Entry with note "Not a Portwood shift"
    Then Ana's Assignment has Hours Status "Approved", Hours Approved By the coordinator, and Hours Approved On today
    And Ben's Time Entry has Status "Rejected"
    And the answer has 2 results, both with success true
    And Ana's Lifetime Hours is 12.00
    And Ben's Time Entry has Why Not Approved "Not a Portwood shift"
    And Ana is checked for new awards through Recognition.evaluateAwards, so she earns the "10 Hours" Milestone
    And the same decision sent through the Flow action PW_ApproveHoursAction gives the same result
    And the call stays within 10 SOQL queries and 4 DML statements

  @card:HRS-003 @api @op:Hours.decideHours @negative
  Scenario: Decide hours is refused: These hours were already approved or rejected
    Given "Ana Ruiz" has a Time Entry with Status "Approved"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rejects Ana's Time Entry
    Then the result for the entry has success false and errorKey "PW_Error_Hrs_Already_Decided"
    And Ana's Time Entry still has Status "Approved"

  @card:HRS-003 @api @op:Hours.decideHours @negative
  Scenario: Rejecting hours without a reason is refused
    Given "Ben Cole" has a Pending Time Entry for 6.00 hours
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rejects Ben's Time Entry with no note
    Then the call is refused with "PW_Error_Hrs_Reason_Needed"
    And Ben's Time Entry still has Status "Pending"

  @card:HRS-003 @api @op:Hours.decideHours @negative
  Scenario: Deciding more than 200 hours lines at once is refused
    Given 201 Pending Time Entries
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator approves all 201 in one decision
    Then the call is refused with "PW_Error_Too_Many"
    And every Time Entry still has Status "Pending"

  @card:HRS-003 @api @op:Hours.decideHours @bulk
  Scenario: A coordinator approves 200 hours lines in one decision
    Given 200 Pending Time Entries for 200 different people, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator approves all 200 in one decision
    Then all 200 Time Entries have Status "Approved"
    And the call stays within 10 SOQL queries, 4 DML statements, and 4000 ms of CPU

  @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead
  Scenario: Hours waiting on shifts the signed-in lead leads, when the org lets leads approve
    Given Portwood Settings has Who Approves Hours "Shift Lead"
      """
      PW_Settings__mdt.Default.PW_Hours_Approval_Mode__c = Shift Lead
      """
    And a Shift "Saturday Food Sort" yesterday whose Lead Volunteer is "Lee Grant"
    And Completed Assignments on it with Hours Status "Pending" for "Ana Ruiz" and "Ben Cole"
    And Lee is signed in with lead tools
    When Lee lists hours waiting on the Saturday Food Sort shift
    Then the answer has 2 items, for Ana and Ben, each with source "Shift"
    And the call stays within 4 SOQL queries and 0 DML statements

  @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative @security
  Scenario: List led hours for approval is refused: You can only do this for shifts you lead
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Shift "Sunday Pantry" yesterday whose Lead Volunteer is "Kim Oduya"
    And "Lee Grant" is signed in with lead tools
    When Lee lists hours waiting on the Sunday Pantry shift
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"

  @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative
  Scenario: Leads cannot approve hours when the org has coordinators approve
    Given Portwood Settings has Who Approves Hours "Coordinator"
    And a Shift yesterday whose Lead Volunteer is "Lee Grant", with Pending hours
    And Lee is signed in with lead tools
    When Lee lists hours waiting on that shift
    Then the call is refused with "PW_Error_Feature_Off"

  @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative
  Scenario: A program's Who Approves Hours wins over Portwood Settings
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Program "Food Pantry" with Who Approves Hours "Coordinator"
    And a Shift "Saturday Food Sort" yesterday in Food Pantry whose Lead Volunteer is "Lee Grant", with Pending hours for "Ana Ruiz"
    And Lee is signed in with lead tools
    When Lee lists the hours waiting on "Saturday Food Sort"
    Then the call is refused with "PW_Error_Feature_Off"
    And a Program with Who Approves Hours "Org Default" follows Portwood Settings, so Lee could list its shift's hours

  @card:HRS-003 @api @op:Hours.decideLedHours @lead
  Scenario: A lead approves or rejects hours on a shift they lead, when the org lets leads approve
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Shift "Saturday Food Sort" yesterday whose Lead Volunteer is "Lee Grant"
    And Completed Assignments on it with Hours Status "Pending" for "Ana Ruiz" (3.00 hours) and "Ben Cole" (3.00 hours)
    And Lee is signed in with lead tools
    When Lee approves Ana's hours, adjusted to 2.50, and rejects Ben's hours with note "Left after 10 minutes"
    Then Ana's Assignment has Hours 2.50 and Hours Status "Approved"
    And Ben's Assignment has Hours Status "Rejected"
    And the answer has 2 results, both with success true
    And the call stays within 10 SOQL queries and 3 DML statements

  @card:HRS-003 @api @op:Hours.decideLedHours @lead @negative @security
  Scenario: A lead cannot decide hours on a shift they do not lead
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Shift "Sunday Pantry" yesterday whose Lead Volunteer is "Kim Oduya", with a Pending Assignment for "Ana Ruiz"
    And "Lee Grant" is signed in with lead tools
    When Lee approves Ana's Sunday Pantry hours
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
    And Ana's Assignment still has Hours Status "Pending"

  @card:HRS-003 @api @op:Hours.listLedHoursForApproval @op:Hours.decideLedHours @lead @negative @security
  Scenario: Hours approval refuses a missing, expired, or forged session
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Shift yesterday whose Lead Volunteer is "Lee Grant", with a Pending Assignment for "Ana Ruiz"
    And these sessions:
      | session                                 |
      | no session                              |
      | a blank session                         |
      | an expired session                      |
      | a revoked session                       |
      | a forged session                        |
      | Ana's session without the lead scope    |
    When listLedHoursForApproval and decideLedHours are each called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check
    And Ana's Assignment still has Hours Status "Pending"

  # ---------------------------------------------------------------------------
  # HRS-004 Check people in on the day (Console: Today)
  # ---------------------------------------------------------------------------

  @card:HRS-004 @api @ui @op:ShiftGeneration.listCalendar @op:Assignment.listShiftRoster @op:Hours.applyRosterActions @op:Hours.closeOutShift
  Scenario: Staff check in three people and close out the shift
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
    And Confirmed Assignments on the shift for "Ana Ruiz", "Ben Cole", and "Dee Shah"
    And a coordinator with the PW_Coordinator permission set group opens Today in the Console
    When the coordinator picks the shift from today's list, clicks Check in next to each of the three people, and later clicks Close out shift and finishes the wizard
    Then the roster shows all three as checked in, then completed
    And each of the three Assignments has Status "Completed" and Hours 3.00
    And the Shift has Status "Completed"
    And the close-out summary shows 3 completed, 0 no-shows, 9.00 hours recorded, and 3 thank-yous queued

  @card:HRS-004 @api @ui @op:Hours.addWalkIn
  Scenario: A walk-in is matched to an existing Contact by email
    Given a Shift "Saturday Food Sort" today
    And a Contact "Rosa Diaz" with email "rosa.diaz@example.org"
    And a coordinator has Today open on that shift
    When the coordinator clicks Add walk-in and enters "Rosa", "Diaz", and "rosa.diaz@example.org"
    Then the screen says Rosa was found as an existing person
    And Rosa shows on the roster as checked in
    And there is still only one Contact with email "rosa.diaz@example.org"

  @card:HRS-004 @api @ui @op:Hours.closeOutShift @negative
  Scenario: A shift that is not today cannot be closed out
    Given a Shift "Sunday Pantry" tomorrow with Confirmed Assignments
    And a coordinator has Today open
    When the coordinator opens the Sunday Pantry shift and tries to close it out
    Then the step shows the message for "PW_Error_Hrs_Shift_Not_Today" in plain words
    And the Shift's Status does not change

  @card:HRS-004 @ui @a11y
  Scenario: Today works by keyboard alone
    Given a coordinator has Today open on a shift with 3 Confirmed Assignments
    When the coordinator checks in a person and opens Close out shift using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-005 Approve hours (Console)
  # ---------------------------------------------------------------------------

  @card:HRS-005 @api @ui @op:Hours.listHoursForApproval @op:Hours.decideHours
  Scenario: A coordinator approves ten entries at once
    Given 10 Pending Time Entries in the Program "Food Pantry" from the last 7 days
    And a coordinator opens Approve Hours in the Console
    When the coordinator filters by Food Pantry, checks all ten lines, and clicks Approve
    Then the screen says 10 approved
    And all 10 Time Entries have Status "Approved"
    And the list no longer shows them

  @card:HRS-005 @api @ui @op:Hours.decideHours @negative
  Scenario: A rejected entry needs a reason
    Given a Pending Time Entry for "Ben Cole"
    And a coordinator has Approve Hours open
    When the coordinator checks Ben's line and clicks Reject without typing a reason
    Then the step asks for a short reason in plain words and does not send the decision
    And Ben's Time Entry still has Status "Pending"

  @card:HRS-005 @api @op:Hours.decideHours @op:Hours.getHoursTotals
  Scenario: Approved hours show on the volunteer totals
    Given "Ana Ruiz" has 10.00 Lifetime Hours and a Pending Time Entry for 2.00 hours
    When a coordinator approves Ana's 2.00 hours through Hours.decideHours
    Then Ana's Lifetime Hours is 12.00
    And Hours.getHoursTotals for Ana answers 12.00 lifetime hours

  @card:HRS-005 @ui @op:Hours.decideHours @negative
  Scenario: Approving hours someone else already decided shows a plain message
    Given a Time Entry for "Ana Ruiz" that another coordinator approved after the list loaded
    And a coordinator has Approve Hours open with Ana's line still showing
    When the coordinator checks Ana's line and clicks Reject with reason "Wrong date"
    Then the step shows the message for "PW_Error_Hrs_Already_Decided" in plain words
    And Ana's Time Entry still has Status "Approved"

  @card:HRS-005 @ui @op:Hours.listHoursForApproval @bulk
  Scenario: The approval list stays usable with 200 lines
    Given 200 Pending hours lines
    When a coordinator opens Approve Hours
    Then the list is paged and sortable by date, person, and hours
    And every line and page control is reachable by keyboard

  @card:HRS-005 @ui @a11y
  Scenario: Approve Hours works by keyboard alone
    Given a coordinator has Approve Hours open with 3 Pending lines
    When the coordinator filters, checks a line, and approves it using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-006 Log hours for someone (Console wizard)
  # ---------------------------------------------------------------------------

  @card:HRS-006 @api @ui @op:Hours.logHours
  Scenario: A coordinator logs two hours for three people
    Given volunteers "Ana Ruiz", "Ben Cole", and "Dee Shah"
    And a coordinator clicks Log hours on the Approve Hours screen
    When the coordinator picks the three people, picks yesterday and 2 hours, checks the answers, and clicks Save
    Then one logHours call with contactIds for the three people gives each of them a Time Entry for yesterday with Hours 2.00
    And the wizard ends on a done step that names the three people

  @card:HRS-006 @api @ui @op:Hours.logHours @negative
  Scenario: Hours in the future are refused
    Given a volunteer "Ana Ruiz"
    And a coordinator is on the date step of Log hours for Ana
    When the coordinator picks tomorrow's date and 2 hours and clicks Save on the review step
    Then the date step shows the message for "PW_Error_Validation" in plain words
    And no Time Entry is created

  @card:HRS-006 @api @ui @op:Hours.logHours @op:Hours.getHoursTotals
  Scenario: The new hours show in the totals
    Given "Ana Ruiz" has 10.00 Lifetime Hours
    And a coordinator logs 2 hours for Ana for yesterday in Log hours
    When the wizard finishes
    Then the done step shows Ana's totals from getHoursTotals with 12.00 lifetime hours

  @card:HRS-006 @ui @op:Hours.logHours @op:Hours.getHoursTotals
  Scenario: Log hours reaches Save with the required answers and the blue button only
    Given a volunteer "Ana Ruiz"
    When a coordinator opens Log hours, gives only the required answers, and clicks only the blue button on each step
    Then the wizard reaches Save, logs the hours, and calls getHoursTotals

  @card:HRS-006 @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
  Scenario: Stop saves a Log hours draft and reopening resumes it
    Given a coordinator is on the date step of Log hours with Ana picked
    When the coordinator clicks the red Stop button
    Then a draft is saved, and reopening Log hours resumes at the date step with Ana picked
    And Back on each step is a plain link

  @card:HRS-006 @ui @a11y
  Scenario: Log hours works by keyboard alone
    Given a coordinator opens Log hours
    When the coordinator completes every step using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-007 Log and see your hours (portal)
  # ---------------------------------------------------------------------------

  @card:HRS-007 @api @ui @op:Hours.getMyHoursTotals @op:Hours.listMyHours @guest
  Scenario: A volunteer sees their hours this year
    Given "Ana Ruiz" has Hours This Year 12.00 and Lifetime Hours 40.00
    And Ana has 4 hours lines this year
    And Ana is signed in to the portal
    When Ana clicks My hours
    Then the page shows 12 hours this year and 40 hours all time
    And the page lists her 4 hours lines with their status

  @card:HRS-007 @api @ui @op:Hours.submitTimeEntry @guest
  Scenario: A volunteer submits two off-site hours
    Given a Program "Youth Mentoring"
    And Ana is signed in to the portal on My hours
    When Ana clicks Add hours, fills in yesterday, 2 hours, Youth Mentoring, and "Phone mentoring call", and clicks Send
    Then a Time Entry exists for Ana with Hours 2.00 and Status "Pending"
    And the new line shows at the top of her list

  @card:HRS-007 @api @ui @op:Hours.listMyHours @guest
  Scenario: Pending hours show as waiting
    Given Ana has a Pending Time Entry for 2.00 hours
    And Ana is signed in to the portal
    When Ana clicks My hours
    Then that line says it is waiting for approval, in words and an icon, not color alone
    And it is not counted in her totals

  @card:HRS-007 @ui @guest @negative @security
  Scenario: My hours with no session goes to Sign in
    Given no portal session is stored in the browser
    When someone opens My hours
    Then the page sends them to Sign in
    And no signed-in operation is called
    And when a call answers 401, the stored session is cleared and Sign in shows

  @card:HRS-007 @ui @op:Hours.listMyHours @guest @bulk
  Scenario: My hours stays usable with 200 lines
    Given Ana has 200 hours lines this year
    And Ana is signed in to the portal
    When Ana clicks My hours
    Then the list is paged and every line is reachable by keyboard

  @card:HRS-007 @ui @guest @a11y
  Scenario: My hours works by keyboard, at 320 px, and at 200% zoom
    Given Ana is signed in to the portal
    When Ana opens My hours and adds hours using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations
    And the session is sent only in the POST body, never in a URL

  # ---------------------------------------------------------------------------
  # HRS-008 Check yourself in with a QR code (portal)
  # ---------------------------------------------------------------------------

  @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest
  Scenario: A volunteer scans the code and is checked in
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 with Check-In Code "SORT-7Q2X" at a Location with no Check-In Distance
    And a Confirmed Assignment on it for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana opens the check-in link from the QR code, checks the shift name, and taps Check in
    Then the page says she is checked in for Saturday Food Sort
    And Ana's Assignment has Status "Checked In"

  @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest @negative
  Scenario: A code for another day is refused
    Given a Shift "Sunday Pantry" tomorrow with Check-In Code "PANTRY-4K9M" and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana scans the Sunday Pantry code today and taps Check in
    Then the page shows the message for "PW_Error_Hrs_Shift_Not_Today" in plain words
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest @negative
  Scenario: Checking in far from the site is refused
    Given a Shift today at a Location with a Check-In Distance of 150 meters, Check-In Code "SORT-7Q2X", and a Confirmed Assignment for "Ana Ruiz"
    And Ana is signed in to the portal and her phone reports a point 2 kilometers away
    When Ana scans the code and taps Check in
    Then the page shows the message for "PW_Error_Hrs_Too_Far" in plain words
    And Ana's Assignment still has Status "Confirmed"

  @card:HRS-008 @ui @guest @negative @security
  Scenario: Self check-in with no session goes to Sign in
    Given no portal session is stored in the browser
    When someone opens the check-in link from the QR code
    Then the page sends them to Sign in and keeps the code to use after sign-in
    And selfCheckIn is not called
    And the code and session never appear in a log line

  @card:HRS-008 @ui @guest @a11y
  Scenario: Self check-in works by keyboard, at 320 px, and at 200% zoom
    Given Ana is signed in to the portal with a check-in link open
    When Ana checks in using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-009 Run your shift as a shift lead (portal lead tools)
  # ---------------------------------------------------------------------------

  @card:HRS-009 @api @ui @op:Assignment.listLedRoster @op:Hours.applyLedRosterActions @op:Hours.closeOutLedShift @lead
  Scenario: A lead checks in the team and closes out
    Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 whose Lead Volunteer is "Lee Grant"
    And Confirmed Assignments on it for "Ana Ruiz", "Ben Cole", and "Dee Shah"
    And Lee is signed in with lead tools
    When Lee clicks Lead tools, then Today, taps Check in next to Ana and Ben, and taps Close out when the shift ends with Dee marked as a no-show
    Then Ana's and Ben's Assignments have Status "Completed"
    And Dee's Assignment has Status "No Show"
    And the page shows 2 completed and 1 no-show

  @card:HRS-009 @api @ui @op:Assignment.listLedRoster @lead @negative @security
  Scenario: A lead cannot open a shift they do not lead
    Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
    And "Lee Grant" is signed in with lead tools
    When Lee opens the lead Today page for the Sunday Pantry shift by its address
    Then the page shows the message for "PW_Error_Hrs_Not_Your_Shift" in plain words and Lee stays signed in
    And no roster for Sunday Pantry is shown

  @card:HRS-009 @api @ui @op:Assignment.listMyLedShifts @op:Assignment.listLedRoster @lead
  Scenario: A lead picks today's shift from the shifts they lead
    Given Shifts "Saturday Food Sort" today and "Tuesday Pantry" in 3 days whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools
    When Lee clicks Lead tools
    Then the page lists "Saturday Food Sort" and then "Tuesday Pantry", from Assignment.listMyLedShifts for the next 7 days
    And clicking "Saturday Food Sort" opens its roster

  @card:HRS-009 @api @ui @op:Impact.listActiveMetricsForLead @op:Impact.logLedImpact @op:Incidents.reportLedIncident @lead
  Scenario: A lead logs impact and an incident
    Given an active Impact Metric "Pounds Sorted"
    And a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools on Today
    When Lee taps Log impact, types 1200 for Pounds Sorted, then reports a Near Miss incident "Pallet slipped off the jack"
    Then an Impact Entry exists for the shift with Pounds Sorted 1200
    And an Incident exists for the shift with Type "Near Miss" and Status "Open"

  @card:HRS-009 @ui @lead @negative @security
  Scenario: Lead Today with no session goes to Sign in
    Given no portal session is stored in the browser
    When someone opens Lead tools, then Today
    Then the page sends them to Sign in
    And no lead operation is called

  @card:HRS-009 @ui @lead @a11y
  Scenario: Lead Today works by keyboard, at 320 px, and at 200% zoom
    Given Lee is signed in with lead tools on Today for a shift with 3 people
    When Lee checks in a person and opens Close out using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-010 Approve hours and find cover as a shift lead (portal lead tools)
  # ---------------------------------------------------------------------------

  @card:HRS-010 @api @ui @op:Hours.listLedHoursForApproval @op:Hours.decideLedHours @lead
  Scenario: A lead approves hours for their shift
    Given Portwood Settings has Who Approves Hours "Shift Lead"
    And a Shift "Saturday Food Sort" yesterday whose Lead Volunteer is "Lee Grant", with Pending hours for "Ana Ruiz" and "Ben Cole"
    And Lee is signed in with lead tools
    When Lee clicks Lead tools, then My team, checks both lines, and taps Approve
    Then Ana's and Ben's Assignments have Hours Status "Approved"
    And the page says 2 approved

  @card:HRS-010 @api @ui @op:Swaps.requestLedCoverage @lead
  Scenario: A lead asks for cover on a short shift
    Given a Shift "Sunday Pantry" in 3 days with 4 People Needed and 2 Confirmed Assignments, whose Lead Volunteer is "Lee Grant"
    And Lee is signed in with lead tools on My team
    When Lee taps Find cover on Sunday Pantry, asks for 2 people, and sends it
    Then a Coverage Request exists for Sunday Pantry asking for 2 people
    And the page shows the request as started

  @card:HRS-010 @api @ui @op:Insights.getLedTeamSummary @lead @security
  Scenario: The team summary shows only the shifts they lead
    Given "Lee Grant" leads 2 Shifts this month with 6 of 8 spots filled
    And "Kim Oduya" leads 3 other Shifts this month
    And Lee is signed in with lead tools
    When Lee opens My team
    Then the summary shows 2 shifts led and a fill rate of 75%
    And nothing from Kim's shifts is counted

  @card:HRS-010 @api @ui @op:Hours.listLedHoursForApproval @lead @negative
  Scenario: Lead approvals say the feature is off when coordinators approve hours
    Given Portwood Settings has Who Approves Hours "Coordinator"
    And Lee is signed in with lead tools
    When Lee opens My team
    Then the approvals part shows the message for "PW_Error_Feature_Off" in plain words
    And the team summary still shows

  @card:HRS-010 @ui @lead @negative @security
  Scenario: Lead My team with no session goes to Sign in
    Given no portal session is stored in the browser
    When someone opens Lead tools, then My team
    Then the page sends them to Sign in
    And no lead operation is called

  @card:HRS-010 @ui @lead @a11y
  Scenario: Lead My team works by keyboard, at 320 px, and at 200% zoom
    Given Lee is signed in with lead tools on My team with 3 lines waiting
    When Lee approves a line and opens Find cover using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # HRS-011 See a volunteer at a glance (Contact record page)
  # ---------------------------------------------------------------------------

  @card:HRS-011 @api @ui @op:Hours.getHoursTotals
  Scenario: The summary shows hours this year and all time
    Given a Contact "Ana Ruiz" with Hours This Year 12.00 and Lifetime Hours 40.00
    And the volunteer summary component pwVolunteerSummary is on the Contact record page
    When a coordinator opens Ana's Contact record
    Then the summary shows 12 hours this year and 40 hours all time

  @card:HRS-011 @api @ui @op:Eligibility.getComplianceSummary
  Scenario: A red badge says what is missing
    Given a Contact "Ben Cole" whose Waiver Signature has expired
    And pwVolunteerSummary is on the Contact record page
    When a coordinator opens Ben's Contact record
    Then the compliance badge is red and says, in words, that the waiver is missing
    And the badge has an icon and words, not color alone

  @card:HRS-011 @ui
  Scenario: Open in Console goes to the person schedule
    Given pwVolunteerSummary is on Ana Ruiz's Contact record page
    When a coordinator clicks Open in Console
    Then the Console opens on Ana's schedule at #/people/<Ana's Contact Id>/schedule

  @card:HRS-011 @ui @a11y
  Scenario: The volunteer summary works by keyboard alone
    Given pwVolunteerSummary is on Ana Ruiz's Contact record page
    When a coordinator tabs through the component
    Then every control is reachable with visible focus
    And the Jest accessibility check (sa11y) finds no violations

  # ---------------------------------------------------------------------------
  # HRS-012 Report on volunteer hours
  # ---------------------------------------------------------------------------

  @card:HRS-012 @api @ui
  Scenario: Hours by program this year match the Console totals
    Given the Program "Food Pantry" has 30.00 approved hours this year from Assignments and 6.00 from Time Entries
    And the Program "Youth Mentoring" has 12.00 approved hours this year
    And the nightly job has saved this year's Hours Metric Snapshots
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator opens the PW_Hours_By_Program report (Hours by Program) in the Portwood Hours folder, which adds up those snapshots by program
    Then the report shows Food Pantry 36.00 and Youth Mentoring 12.00 for this year
    And those numbers match the hours the Console shows for each program

  @card:HRS-012 @api @ui
  Scenario: No-show rate by program shows
    Given the Program "Food Pantry" has 18 Completed and 2 No Show Assignments this year
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator opens the PW_No_Show_Rate_By_Program report in the Portwood Hours folder
    Then Food Pantry shows a no-show rate of 10%

  @card:HRS-012 @api @ui
  Scenario: The dashboard refreshes with new hours
    Given the Portwood Hours dashboard (PW_Hours_Dashboard) shows Food Pantry with 36.00 hours this year
    And a coordinator approves a new 4.00-hour Time Entry in Food Pantry
    When the coordinator opens the Portwood Hours dashboard and clicks Refresh
    Then Food Pantry shows 40.00 hours this year
    And each dashboard chart shows the same numbers as its source report

  @card:HRS-012 @api @negative @security
  Scenario: A user without Portwood permission sets cannot open the hours reports
    Given a user with no Portwood permission set
    When that user tries to open the Portwood Hours report folder and dashboard folder
    Then the folders are not shown to them

  @card:HRS-012 @api @bulk
  Scenario: Hours reports run with 2,000 source records
    Given a regression org seeded with 2,000 Assignments and Time Entries from the sample data plan
    When each report in the Portwood Hours folder runs
    Then each report finishes inside the standard report limits

  @card:HRS-014 @api @op:Hours.getHoursTotals
  Scenario: Totals for a date range count only the hours dated in it
    Given Portwood Settings has Value of an Hour 34.79
    And "Ana Ruiz" has a Completed Assignment with 3.00 Approved hours on 2027-03-05
    And Ana has Approved Time Entries of 2.00 hours on 2027-03-31 and 4.00 hours on 2027-04-01, and a Pending Time Entry of 1.00 hours on 2027-03-10
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for Ana's totals from 2027-03-01 to 2027-03-31
    Then Ana's entry has rangeHours 5.00, rangeValueOfTime 173.95, and rangeShifts 1
    And asking without a range gives no rangeHours and the same hoursThisYear and lifetimeHours as before

  @card:HRS-014 @api @op:Hours.getHoursTotals @bulk
  Scenario: Totals for 200 people over a date range in one call
    Given 200 Contacts, each with Approved hours dated last month, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for totals for all 200 for last month
    Then the answer has 200 entries, each with rangeHours
    And the call stays within 4 SOQL queries, 0 DML statements, and 500 ms of CPU

  @card:HRS-014 @api @op:Hours.sumHours @system
  Scenario: Add up a range's hours by program
    Given Portwood Settings has Value of an Hour 34.79
    And a Program "Food Pantry" where "Ana Ruiz" has a Completed Assignment with 3.00 Approved hours and an Approved Time Entry of 2.00 hours, both dated last month
    And a Program "Tutoring" where "Ana Ruiz" and "Ben Cole" each have an Approved Time Entry of 4.00 hours dated last month
    When the system calls Hours.sumHours for last month and both programs
    Then the answer has hours 13.00, valueOfTime 452.27, and volunteers 2
    And its byProgram lines are "Food Pantry" 5.00 hours with 1 volunteer and "Tutoring" 8.00 hours with 2 volunteers

  @card:HRS-014 @api @op:Hours.sumHours @system @bulk
  Scenario: Adding up hours costs the same queries for 5,000 people as for 5
    Given a Program "Food Pantry" where 5,000 volunteers have 40,000 Approved hours rows dated last month, made by the factory
    When the system calls Hours.sumHours for last month and "Food Pantry"
    Then the answer has volunteers 5000
    And the call stays within 2 SOQL queries, 0 DML statements, and 3000 ms of CPU

  @card:HRS-015 @api @op:Hours.logHours @negative
  Scenario: Hours logged past the daily limit count the shifts already on that day
    Given a volunteer "Ana Ruiz" with a Completed Assignment of 8 hours yesterday
    And a coordinator with the PW_Coordinator permission set group
    And Portwood Settings has Most Hours in a Day 12, the default
    When the coordinator logs 5 hours for Ana on yesterday's date
    Then the call is refused with "PW_Error_Hrs_Hours_Too_High"
    And no Time Entry is created
    And logging 4 hours for Ana on yesterday's date works

  @card:HRS-015 @api @op:Hours.applyLedRosterActions @lead
  Scenario: A shift lead's check-out past the daily limit is kept, capped, and left for approval
    Given Portwood Settings has Most Hours in a Day 12, the default
    And the program "Food Rescue" has Who Approves Hours "Automatic"
    And "Ana Ruiz" already has a Completed Assignment with 10 hours today
    And Ana is Checked In on a "Food Rescue" Shift "Evening Sort" today whose Lead Volunteer is "Lee Grant", with Check-In Time 4 hours ago
    And Lee is signed in with lead tools
    When Lee sends a CheckOut action for Ana's Assignment
    Then the action is done and Ana's Assignment has Status "Completed"
    And Ana's Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve
