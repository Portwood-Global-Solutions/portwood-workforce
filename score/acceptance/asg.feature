@module:asg
Feature: Assignment
  Puts people on shifts and takes them off: staff assignment, self sign-up in the portal, group
  sign-up, cancellations, rosters, and each person's schedule. Every sign-up goes through
  Eligibility first, so the portal, the Console, and Flow all get the same answer.

  # ---------------------------------------------------------------------------
  # ASG-001 Assignment service: staff
  # ---------------------------------------------------------------------------

  @card:ASG-001 @api @op:Assignment.assignPeople
  Scenario: Staff assign people to a shift; ineligible people come back with reasons, and a full shift waitlists them
    Given a Shift "Saturday Food Sort" tomorrow from 9:00 to 12:00 with 2 People Needed and 1 Confirmed Assignment
      """
      Shift = PW_Shift__c (PW_Start__c, PW_End__c, PW_Capacity__c = 2, PW_Status__c = Open)
      Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Source__c, PW_Waitlist_Position__c)
      Settings = PW_Settings__mdt.Default (PW_Waitlist_Enabled__c = true)
      """
    And the shift's Role needs an Active Waiver Template "General Waiver 2027"
    And three Active volunteers "Ana Ruiz", "Ben Cole", and "Cal Diaz"
    And Ana and Cal have a Valid Waiver Signature for "General Waiver 2027", and Ben has none
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns Ana, Ben, and Cal to the shift with notify "Email"
    Then the answer has one result per person
    And Ana's result has Status "Confirmed" and an assignmentId, and her Assignment has Source "Console"
    And Ben's result has no assignmentId, Status "Requested", and a blocking reason with code "MissingWaiver"
    And Ben has no Assignment on the shift
    And Cal's result has Status "Waitlisted" and waitlistPosition 1, and his Assignment has Waitlist Position 1
    And a PW_Shift_Confirmation email is queued for Ana and a PW_Waitlist_Joined email is queued for Cal
    And a PW_Assignment_Changed__e event is published for Ana's and Cal's Assignments
    And the call stays within 14 SOQL queries and 3 DML statements

  @card:ASG-001 @api @op:Assignment.cancelAssignments
  Scenario: Cancel assignments, tell the people if asked, and hand the open spots to the waitlist
    Given a full Shift "Saturday Food Sort" tomorrow with 2 People Needed
    And Confirmed Assignments on the shift for "Ana Ruiz" and "Ben Cole"
    And a Waitlisted Assignment for "Cal Diaz" with Waitlist Position 1, and Cal is eligible
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator cancels Ana's Assignment with reason "Moved away" and notify "Email"
    Then Ana's Assignment has Status "Cancelled", Cancelled On today, and Cancel Reason "Moved away"
    And a PW_Booking_Cancelled email is queued for Ana
    And Waitlist.promoteNext is queued to fill the open spot on the shift
    And Cal's Assignment then has Status "Confirmed" and no Waitlist Position
    And a PW_Assignment_Changed__e event is published for Ana's Assignment with Old Status "Confirmed"
    And the call stays within 8 SOQL queries and 2 DML statements

  @card:ASG-001 @api @op:Assignment.cancelAssignments
  Scenario: Cancelling with notify None sends no email
    Given a Shift "Saturday Food Sort" tomorrow with a Confirmed Assignment for "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator cancels Ana's Assignment with notify "None"
    Then Ana's Assignment has Status "Cancelled"
    And no email is queued for Ana

  @card:ASG-001 @api @op:Assignment.listShiftRoster
  Scenario: List everyone on a shift, first-timers flagged (roster card, Shift page)
    Given a Shift "Saturday Food Sort" tomorrow from 9:00 to 12:00 at the Location "Main Warehouse" for the Role "Sorter"
    And Confirmed Assignments on the shift for "Ana Ruiz", who has 4 Shifts Completed, and "Ben Cole", who has none
    And a Cancelled Assignment on the shift for "Dee Shah"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator opens the roster for the shift
    Then the answer lists Ana, Ben, and Dee with their Status
    And each line has shiftName "Saturday Food Sort", roleName "Sorter", locationName "Main Warehouse", and workerType "Volunteer"
    And Ben's line has firstShift true and Ana's has firstShift false
    And the call stays within 3 SOQL queries and 0 DML statements

  @card:ASG-001 @api @op:Assignment.listPersonSchedule
  Scenario: List one person's assignments in a date range (Volunteer 360 Upcoming and History tabs)
    Given a volunteer "Ana Ruiz"
    And Ana has a Completed Assignment 10 days ago with Hours 3.00, a Confirmed Assignment in 5 days, and a Confirmed Assignment in 60 days
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator lists Ana's schedule from 30 days ago to 30 days from today
    Then the answer has 2 lines: the Completed one with hours 3.00 and the Confirmed one in 5 days
    And the Assignment in 60 days is not in the answer
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:ASG-001 @api @op:Assignment.rateAssignments
  Scenario: Save private staff ratings on finished assignments
    Given a Shift "Saturday Food Sort" that ended yesterday
    And Completed Assignments on the shift for "Ana Ruiz" and "Ben Cole"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rates Ana 5 with note "Great with new people" and Ben 3
    Then Ana's Assignment has Staff Rating 5 and Ben's has Staff Rating 3
      """
      Staff Rating = PW_Assignment__c.PW_Staff_Rating__c
      """
    And the answer has a successful RecordResult for each Assignment
    And the call stays within 1 SOQL query and 1 DML statement

  @card:ASG-001 @api @op:Assignment.rateAssignments @negative
  Scenario: A rating outside 1 to 5 is refused for that line only
    Given Completed Assignments for "Ana Ruiz" and "Ben Cole" on a shift that ended yesterday
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rates Ana 6 and Ben 4
    Then Ana's RecordResult has success false and errorKey "PW_Error_Validation"
    And Ben's RecordResult has success true and Ben's Assignment has Staff Rating 4
    And Ana's Assignment has no Staff Rating

  @card:ASG-001 @api @op:Assignment.assignPeople @negative
  Scenario: Assign people is refused: This shift is full. You can join the waitlist instead
    Given a Shift "Saturday Food Sort" tomorrow with 1 People Needed and 1 Confirmed Assignment
    And Portwood Settings has Waitlists On unchecked
    And an eligible volunteer "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns Ana to the shift with notify "None"
    Then the call is refused with "PW_Error_Asg_Shift_Full"
    And Ana has no Assignment on the shift
    And no PW_Assignment_Changed__e event is published

  @card:ASG-001 @api @op:Assignment.assignPeople @negative
  Scenario: Assign people is refused when the request has no shift
    Given an eligible volunteer "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns Ana with a blank shiftId
    Then the call is refused with "PW_Error_Validation"
    And no Assignment is created

  @card:ASG-001 @api @op:Assignment.assignPeople @negative
  Scenario: Assign people is refused for more than 200 people
    Given a Shift "Warehouse Blitz" tomorrow with 300 People Needed
    And 201 eligible volunteers
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns all 201 to the shift in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Assignment is created

  @card:ASG-001 @api @op:Assignment.assignPeople @negative
  Scenario: Assign people is refused for a shift that was deleted
    Given a Shift "Saturday Food Sort" that was deleted after the screen loaded
    And an eligible volunteer "Ana Ruiz"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns Ana to the deleted shift's Id
    Then the call is refused with "PW_Error_Not_Found"
    And no Assignment is created

  @card:ASG-001 @api @op:Assignment.assignPeople @op:Assignment.listShiftRoster @negative @security
  Scenario: Staff assignment sees and changes nothing for a user without a Portwood permission set
    Given a Shift "Saturday Food Sort" tomorrow with a Confirmed Assignment for "Ana Ruiz"
    And an eligible volunteer "Ben Cole"
    And a user with none of the PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, or PW_Chapter_Coordinator permission set groups
    When that user assigns Ben to the shift
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And Ben has no Assignment on the shift
    And the same user's roster call for the shift is refused the same way

  @card:ASG-001 @api @op:Assignment.assignPeople @bulk
  Scenario: Staff assign 200 people to one shift in one call
    Given a Shift "Warehouse Blitz" tomorrow with 200 People Needed
    And 200 Active volunteers with Valid waivers, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator assigns all 200 to the shift with notify "None"
    Then 200 Assignments exist on the shift with Status "Confirmed"
    And 200 PW_Assignment_Changed__e events are published
    And the call stays within 14 SOQL queries, 3 DML statements, and 4000 ms of CPU

  @card:ASG-001 @api @op:Assignment.rateAssignments @bulk
  Scenario: Staff rate 200 finished assignments in one call
    Given 200 Completed Assignments on shifts that ended yesterday, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rates all 200 with rating 4
    Then all 200 Assignments have Staff Rating 4
    And the answer has 200 successful RecordResults
    And the call stays within 1 SOQL query, 1 DML statement, and 800 ms of CPU

  @card:ASG-001 @api @op:Assignment.cancelAssignments @bulk
  Scenario: Staff cancel 200 assignments in one call
    Given a Shift "Warehouse Blitz" tomorrow with 200 Confirmed Assignments, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator cancels all 200 with reason "Weather" and notify "None"
    Then all 200 Assignments have Status "Cancelled" and Cancel Reason "Weather"
    And the call stays within 8 SOQL queries, 2 DML statements, and 3000 ms of CPU

  # ---------------------------------------------------------------------------
  # ASG-002 Assignment service: portal
  # ---------------------------------------------------------------------------

  @card:ASG-002 @api @op:Assignment.claimShift @guest
  Scenario: The signed-in person claims an open shift; a full shift puts them on the waitlist
    Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
    And an open Shift "Saturday Food Sort" tomorrow with 3 People Needed and 1 Confirmed Assignment
    And a full Shift "Sunday Pantry" in 2 days with 1 People Needed and 1 Confirmed Assignment
    And Portwood Settings has Waitlists On checked
    When Ana claims "Saturday Food Sort"
    Then the answer has Status "Confirmed" and an assignmentId
    And Ana has an Assignment on the shift with Status "Confirmed" and Source "Portal"
    And a PW_Shift_Confirmation email is queued for Ana
    And a PW_Assignment_Changed__e event is published for the new Assignment
    And when Ana claims "Sunday Pantry" the answer has Status "Waitlisted" and waitlistPosition 1
    And each call stays within 12 SOQL queries and 2 DML statements

  @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest
  Scenario: A group leader or household manager books members of their own group or family onto one shift
    Given a Volunteer Group "Ruiz Family" with Group Type "Family" whose Leader is "Ana Ruiz"
      """
      Volunteer Group = PW_Volunteer_Group__c (PW_Leader__c, PW_Group_Type__c)
      Group Member = PW_Group_Member__c (PW_Volunteer_Group__c, PW_Contact__c, PW_Member_Type__c)
      """
    And Group Members "Luis Ruiz" (Member) and "Mia Ruiz" (Minor, age 15, with a Guardian waiver signed by Ana)
    And an open Shift "Park Cleanup" tomorrow with 10 People Needed and Minimum Age 14 on its Role
    And Ana is signed in to the portal
    When Ana books Luis and Mia onto "Park Cleanup"
    Then the answer has one result per member, each with Status "Confirmed"
    And Luis and Mia each have an Assignment on the shift with Group "Ruiz Family" and Source "Portal"
    And a PW_Assignment_Changed__e event is published for each new Assignment
    And the call stays within 14 SOQL queries and 2 DML statements

  @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @negative @security
  Scenario: A group leader cannot book someone outside their group
    Given a Volunteer Group "Ruiz Family" whose Leader is "Ana Ruiz", with Group Member "Luis Ruiz"
    And a volunteer "Zoe Park" who is in no group of Ana's
    And an open Shift "Park Cleanup" tomorrow
    And Ana is signed in to the portal
    When Ana books Luis and Zoe onto "Park Cleanup"
    Then the call is refused with "PW_Error_Asg_Not_Your_Member" and status 400
    And neither Luis nor Zoe has an Assignment on the shift

  @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @negative
  Scenario: A member who is not eligible comes back with the reason
    Given a Volunteer Group "Ruiz Family" whose Leader is "Ana Ruiz", with Group Member "Mia Ruiz", age 12
    And an open Shift "Warehouse Sort" tomorrow whose Role has Minimum Age 16
    And Ana is signed in to the portal
    When Ana books Mia onto "Warehouse Sort"
    Then the call is refused with "PW_Error_Asg_Not_Eligible", or Mia's result has a blocking reason with code "BelowMinimumAge"
    And Mia has no Assignment on the shift

  @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest
  Scenario: The signed-in person cancels one of their own shifts
    Given a volunteer "Ana Ruiz" signed in to the portal
    And a Confirmed Assignment for Ana on a Shift "Saturday Food Sort" in 5 days
    When Ana cancels that Assignment with reason "Family event"
    Then the answer has Status "Cancelled"
    And Ana's Assignment has Status "Cancelled", Cancelled On today, and Cancel Reason "Family event"
    And a PW_Assignment_Changed__e event is published with Old Status "Confirmed"
    And a PW_Booking_Cancelled email is queued for Ana
    And Waitlist.promoteNext is queued for "Saturday Food Sort"
    And the call stays within 5 SOQL queries and 2 DML statements

  @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest @negative
  Scenario: Cancel my assignment is refused: This shift starts too soon to cancel here. Call your coordinator
    Given a volunteer "Ana Ruiz" signed in to the portal
    And Portwood Settings has Cancel Cutoff (Hours Before) 2, the default
    And a Confirmed Assignment for Ana on a Shift "Saturday Food Sort" that starts in 90 minutes
    When Ana cancels that Assignment
    Then the call is refused with "PW_Error_Asg_Too_Late_To_Cancel" and status 400
    And Ana's Assignment still has Status "Confirmed"

  @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest @negative @security
  Scenario: A volunteer cannot cancel another person's assignment
    Given volunteers "Ana Ruiz" and "Ben Cole"
    And a Confirmed Assignment for Ben on a Shift "Saturday Food Sort" in 5 days
    And Ana is signed in to the portal
    When Ana cancels Ben's Assignment by its Id
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And Ben's Assignment still has Status "Confirmed"
    And no PW_Assignment_Changed__e event is published

  @card:ASG-013 @api @op:Assignment.listMySchedule @guest
  Scenario: The signed-in person's shifts in a date range (My Schedule, My Dashboard)
    Given a volunteer "Ana Ruiz" signed in to the portal
    And Ana has a Confirmed Assignment in 3 days, a Waitlisted Assignment in 10 days, and a Confirmed Assignment in 60 days
    And another volunteer "Ben Cole" has a Confirmed Assignment in 3 days
    When Ana lists her schedule from today to 30 days from today
    Then the answer has Ana's two lines, in date order, with their Status
    And no line belongs to Ben
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:ASG-013 @api @op:Assignment.listMySchedule @guest @negative
  Scenario: My schedule is refused when the end date is before the start date
    Given a volunteer "Ana Ruiz" signed in to the portal
    When Ana lists her schedule from 30 days from today to today
    Then the call is refused with "PW_Error_Validation" and status 400

  @card:ASG-014 @api @op:Assignment.listMyLedShifts @lead
  Scenario: The shifts a lead leads, soonest first
    Given Shifts "Saturday Food Sort" in 3 days and "Tuesday Pantry" tomorrow whose Lead Volunteer is "Lee Grant"
    And a Shift "Sunday Pantry" tomorrow whose Lead Volunteer is "Kim Ono"
    And Lee is signed in with lead tools
    When Lee lists the shifts they lead from today to 7 days from today
    Then the answer has 2 ShiftViews: "Tuesday Pantry" and then "Saturday Food Sort"
    And it never includes "Sunday Pantry"
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:ASG-014 @api @op:Assignment.listMyLedShifts @lead @negative
  Scenario: Shifts I lead is refused for a range over 31 days
    Given a shift lead "Lee Grant" signed in with lead tools
    When Lee lists the shifts they lead from today to 32 days from today
    Then the call is refused with "PW_Error_Validation" and status 400

  @card:ASG-013 @api @op:Assignment.listLedRoster @lead
  Scenario: The roster of a shift the signed-in lead leads today, first-timers flagged
    Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
    And Confirmed Assignments on the shift for "Ana Ruiz", who has 4 Shifts Completed, and "Ben Cole", who has none
    And Lee is signed in with lead tools
    When Lee opens the roster for the shift
    Then the answer lists Ana and Ben
    And Ben's line has firstShift true and Ana's has firstShift false
    And the call stays within 4 SOQL queries and 0 DML statements

  @card:ASG-013 @api @op:Assignment.listLedRoster @lead @negative @security
  Scenario: A lead cannot open the roster of a shift they do not lead
    Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Ono"
    And a shift lead "Lee Grant" signed in with lead tools
    When Lee opens the roster for "Sunday Pantry"
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift" and Lee stays signed in
    And the answer holds no names from the roster

  @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
  Scenario: Claim shift is refused: You can't take this shift yet. See what's missing below
    Given an Active volunteer "Ana Ruiz" with no Waiver Signature, signed in to the portal
    And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
    When Ana claims the shift
    Then the call is refused with "PW_Error_Asg_Not_Eligible" and status 400
    And Ana has no Assignment on the shift

  @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
  Scenario: Claim shift is refused: You already have a shift at that time
    Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
    And Ana has a Confirmed Assignment tomorrow from 9:00 to 12:00
    And an open Shift "Sorting Line" tomorrow from 10:00 to 13:00
    When Ana claims "Sorting Line"
    Then the call is refused with "PW_Error_Asg_Overlap" and status 400
    And Ana has no Assignment on "Sorting Line"

  @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
  Scenario: Claim shift is refused for a shift that does not exist
    Given an Active volunteer "Ana Ruiz" signed in to the portal
    And a Shift that was deleted
    When Ana claims the deleted shift's Id
    Then the call is refused with "PW_Error_Not_Found" and status 404
    And no Assignment is created

  @card:ASG-002 @api @op:Assignment.claimShift @op:Assignment.claimShiftForMembers @guest @negative @security
  Scenario: Assignment portal refuses a missing, expired, or forged session
    Given an open Shift "Saturday Food Sort" today
    And these sessions:
      | session                                  |
      | no session                               |
      | a blank session                          |
      | an expired session                       |
      | a revoked session                        |
      | a forged session                         |
      | a Kiosk session without the self scope   |
    When claimShift and claimShiftForMembers are called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check
    And no Assignment changes and no PW_Assignment_Changed__e event is published

  @card:ASG-013 @api @op:Assignment.cancelMyAssignment @op:Assignment.listMySchedule @op:Assignment.listLedRoster @guest @lead @negative @security
  Scenario: My schedule, cancel, and the lead roster refuse a missing, expired, or forged session
    Given an open Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
    And a Confirmed Assignment on it for "Ana Ruiz"
    And these sessions:
      | session                                  |
      | no session                               |
      | a blank session                          |
      | an expired session                       |
      | a revoked session                        |
      | a forged session                         |
      | a Kiosk session without the self scope   |
    When cancelMyAssignment, listMySchedule, and listLedRoster are called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check
    And no Assignment changes and no PW_Assignment_Changed__e event is published
    But listLedRoster with Ana's session (self scope, no lead scope) also answers status 401

  @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @bulk
  Scenario: A group leader books 50 members onto one shift in one call
    Given a Volunteer Group "Acme Volunteers" with Group Type "Company Team" whose Leader is "Ana Ruiz"
    And 50 eligible Group Members, made by the factory
    And an open Shift "Warehouse Blitz" tomorrow with 60 People Needed
    And Ana is signed in to the portal
    When Ana books all 50 members onto the shift
    Then 50 Assignments exist on the shift with Status "Confirmed" and Group "Acme Volunteers"
    And the call stays within 14 SOQL queries, 2 DML statements, and 2500 ms of CPU

  # ---------------------------------------------------------------------------
  # ASG-003 Fill a shift (Console)
  # ---------------------------------------------------------------------------

  @card:ASG-003 @api @ui @op:Assignment.listShiftRoster @op:Eligibility.checkEligibility @op:Assignment.assignPeople
  Scenario: A coordinator adds two people to a shift
    Given a Shift "Saturday Food Sort" tomorrow with 10 People Needed and 8 Confirmed Assignments
      """
      Shift = PW_Shift__c (PW_Capacity__c = 10)
      Assignment = PW_Assignment__c (PW_Status__c = Confirmed)
      """
    And two eligible volunteers, "Ana Ruiz" and "Ben Cole"
    And a coordinator has Fill a Shift open on the shift
    When the coordinator picks Ana and Ben, sees both marked eligible, and presses Add to shift
    Then the roster shows Ana and Ben with Status "Confirmed"
    And each of them has an Assignment on the shift with Status "Confirmed" and Source "Console"
    And the screen shows 0 spots left

  @card:ASG-003 @api @ui @op:Eligibility.checkEligibility
  Scenario: A person missing a waiver is shown why before saving
    Given a Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
    And a volunteer "Ben Cole" with no Waiver Signature
    And a coordinator has Fill a Shift open on the shift
    When the coordinator picks Ben
    Then Ben is marked not eligible with the reason for "MissingWaiver" in plain words and its next step
    And Add to shift stays off for Ben unless the coordinator types an override reason
    And no Assignment is created for Ben

  @card:ASG-003 @api @ui @op:Assignment.listShiftRoster @op:Assignment.rateAssignments
  Scenario: A coordinator rates people after the shift
    Given a Shift "Saturday Food Sort" that ended yesterday
    And Completed Assignments on the shift for "Ana Ruiz" and "Ben Cole"
    And a coordinator has Fill a Shift open on the shift
    When the coordinator gives Ana 5 stars and Ben 4 stars and presses Save ratings
    Then Ana's Assignment has Staff Rating 5 and Ben's has Staff Rating 4
    And the screen says the ratings were saved

  @card:ASG-003 @ui @op:Assignment.assignPeople @negative
  Scenario: Fill a Shift shows the full-shift message on the step
    Given a coordinator has Fill a Shift open on a shift
    And the assignPeople call fails with "PW_Error_Asg_Shift_Full"
    When the coordinator presses Add to shift
    Then the step shows the message for "PW_Error_Asg_Shift_Full" in plain words
    And the roster does not change

  @card:ASG-003 @ui @op:Assignment.listShiftRoster @negative
  Scenario: Fill a Shift shows plain messages for other errors
    Given a coordinator has Fill a Shift open on a shift
    When the operations fail in turn with "PW_Error_Not_Found", "PW_Error_Validation", "PW_Error_Too_Many", and "PW_Error_Elg_Unknown_Shift"
    Then the step shows the message for each label key in plain words
    And no raw error text or stack trace is shown

  @card:ASG-003 @ui @op:Assignment.listShiftRoster @bulk
  Scenario: A roster of 200 people stays usable
    Given a Shift "Warehouse Blitz" with 200 Confirmed Assignments
    When a coordinator opens Fill a Shift on the shift
    Then the roster is paged and can be sorted by name and status
    And every row can be reached by keyboard

  @card:ASG-003 @ui @a11y
  Scenario: Fill a Shift works by keyboard alone
    Given a coordinator has Fill a Shift open on a shift with 3 Confirmed Assignments
    When the coordinator adds a person and saves a rating using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # ASG-004 Sign up for a shift (portal)
  # ---------------------------------------------------------------------------

  @card:ASG-004 @api @ui @op:ShiftGeneration.listOpenShifts @op:Assignment.claimShift @guest
  Scenario: A volunteer signs up for an open shift
    Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
    And an open public Shift "Saturday Food Sort" tomorrow with 3 Open Spots
    When Ana opens Sign Up for Shifts and presses Sign up on "Saturday Food Sort"
    Then the page says she is signed up and shows the shift time and place
    And Ana has an Assignment on the shift with Status "Confirmed" and Source "Portal"
    And a PW_Shift_Confirmation email is queued for Ana

  @card:ASG-004 @api @ui @op:Assignment.claimShift @op:Waitlist.getMyWaitlistPlace @guest
  Scenario: A full shift offers the waitlist and shows the place
    Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
    And a full Shift "Sunday Pantry" tomorrow with 1 Waitlisted Assignment already
    And Portwood Settings has Waitlists On checked
    When Ana presses Join the waitlist on "Sunday Pantry"
    Then Ana has an Assignment on the shift with Status "Waitlisted" and Waitlist Position 2
    And the page says she is number 2 in line, with 1 person ahead of her

  @card:ASG-004 @api @ui @op:Eligibility.checkMyEligibility @guest
  Scenario: A missing waiver is shown with a link to sign it
    Given an Active volunteer "Ana Ruiz" with no Waiver Signature, signed in to the portal
    And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
    When Ana opens the shift on Sign Up for Shifts
    Then the page says she needs to sign the waiver first, in plain words
    And it shows a link to sign "General Waiver 2027"
    And the Sign up button is not offered for that shift
    And no Assignment is created

  @card:ASG-004 @ui @op:Assignment.claimShift @guest @negative
  Scenario: Sign up shows the overlap message on the page
    Given Ana is signed in and has Sign Up for Shifts open
    And the claimShift call fails with "PW_Error_Asg_Overlap"
    When Ana presses Sign up on a shift
    Then the page shows the message for "PW_Error_Asg_Overlap" in plain words
    And the page shows the same way for "PW_Error_Asg_Not_Eligible", "PW_Error_Not_Found", and "PW_Error_Validation"

  @card:ASG-004 @ui @guest @security
  Scenario: Sign up for shifts with no session goes to Sign in
    Given no portal session is stored in the browser
    When a person opens Sign Up for Shifts
    Then the page sends them to Sign in
    And no signed-in operation is called
    And when a signed-in call answers 401, the stored session is cleared and Sign in is shown
    And the session is sent only in the POST body, never in a URL or a log line

  @card:ASG-004 @ui @guest @a11y
  Scenario: Sign up for shifts works by keyboard, on a small phone, and zoomed in
    Given Ana is signed in and has Sign Up for Shifts open with 3 shifts
    When Ana signs up for a shift using only the keyboard at 320 px wide and again at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:ASG-004 @ui @op:ShiftGeneration.listOpenShifts @guest @bulk
  Scenario: A list of 200 open shifts stays usable
    Given Ana is signed in and 200 open public shifts are listed
    When Ana opens Sign Up for Shifts
    Then the list is paged and can be sorted by date
    And every shift can be reached by keyboard

  # ---------------------------------------------------------------------------
  # ASG-005 See and change your schedule (portal)
  # ---------------------------------------------------------------------------

  @card:ASG-005 @api @ui @op:Assignment.listMySchedule @op:Assignment.cancelMyAssignment @guest
  Scenario: A volunteer cancels a shift and the spot opens
    Given a full Shift "Saturday Food Sort" in 5 days with 2 People Needed
    And a volunteer "Ana Ruiz" with a Confirmed Assignment on it, signed in to the portal
    When Ana opens My Schedule, presses Cancel on "Saturday Food Sort", and confirms
    Then the page no longer lists the shift as upcoming
    And Ana's Assignment has Status "Cancelled"
    And the shift shows 1 Open Spot

  @card:ASG-005 @api @ui @op:Messaging.getMyCalendarFeed @op:Messaging.newMyCalendarFeed @guest
  Scenario: A volunteer adds their schedule to their phone calendar
    Given a volunteer "Ana Ruiz" with two Confirmed Assignments and no calendar link, signed in to the portal
    When Ana opens My Schedule and presses Add to my calendar
    Then the page shows her private calendar link once, to copy or open, and says it is shown only once
    And the link is the site's address, then its API path, then the feedPath newMyCalendarFeed answered, and a calendar app that asks the real site for it gets text/calendar with her two shifts
    And Ana's Contact now has a Calendar Feed Digest and Calendar Feed Made On today
      """
      Calendar Feed Digest = Contact.PW_Calendar_Feed_Digest__c (SHA-256 hex, never the link key itself)
      """
    When Ana leaves My Schedule and comes back
    Then the page says her calendar link is on, made today, with Get a new link and Turn off, and does not show the link

  @card:ASG-005 @api @ui @op:Messaging.newMyCalendarFeed @op:Messaging.turnOffMyCalendarFeed @guest @security
  Scenario: A volunteer replaces or turns off their calendar link
    Given a volunteer "Ana Ruiz" with a calendar link, signed in to the portal
    When Ana opens My Schedule, presses Get a new link, and confirms that the old link will stop working
    Then the page shows the new link once, and the old link answers 404
    When Ana presses Turn off and confirms
    Then the page says her calendar link is off and shows Add to my calendar
    And the new link answers 404

  @card:ASG-005 @api @ui @op:Eligibility.getMyComplianceSummary @guest
  Scenario: A to-do shows a waiver to sign
    Given a volunteer "Ana Ruiz" whose Waiver Signature for "General Waiver 2026" Expired yesterday, signed in to the portal
    And Ana has a Confirmed Assignment in 5 days whose Role needs that waiver series
    When Ana opens My Schedule
    Then a to-do says to sign the waiver, with a link to sign it
    And the shift shows that something is missing before she can serve

  @card:ASG-005 @ui @op:Assignment.cancelMyAssignment @guest @negative
  Scenario: My Schedule shows the too-late-to-cancel message
    Given Ana is signed in and has My Schedule open
    And the cancelMyAssignment call fails with "PW_Error_Asg_Too_Late_To_Cancel"
    When Ana presses Cancel on a shift and confirms
    Then the page shows the message for "PW_Error_Asg_Too_Late_To_Cancel" in plain words
    And the shift stays on her list
    And the page shows the same way for "PW_Error_Not_Found" and "PW_Error_Validation"

  @card:ASG-005 @ui @guest @security
  Scenario: My Schedule with no session goes to Sign in
    Given no portal session is stored in the browser
    When a person opens My Schedule
    Then the page sends them to Sign in
    And no signed-in operation is called
    And when a signed-in call answers 401, the stored session is cleared and Sign in is shown
    And the session is sent only in the POST body, never in a URL or a log line

  @card:ASG-005 @ui @guest @a11y
  Scenario: My Schedule works by keyboard, on a small phone, and zoomed in
    Given Ana is signed in and has My Schedule open with 3 upcoming shifts
    When Ana cancels a shift using only the keyboard at 320 px wide and again at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:ASG-005 @ui @op:Assignment.listMySchedule @guest @bulk
  Scenario: A schedule of 200 shifts stays usable
    Given Ana is signed in and has 200 Confirmed Assignments in the next year
    When Ana opens My Schedule
    Then the list is paged and in date order
    And every shift can be reached by keyboard

  # ---------------------------------------------------------------------------
  # ASG-006 Fill a shift from its record page (LWC)
  # ---------------------------------------------------------------------------

  @card:ASG-006 @api @ui @op:Assignment.assignPeople @op:Assignment.listShiftRoster
  Scenario: A coordinator adds a person from the Shift page
    Given a Shift "Saturday Food Sort" tomorrow with 5 People Needed and 2 Confirmed Assignments
    And an eligible volunteer "Ana Ruiz"
    And a coordinator has the Shift record page open with the roster card
    When the coordinator picks Ana in Quick add and presses Add
    Then the roster card lists Ana with Status "Confirmed"
    And Ana has an Assignment on the shift with Status "Confirmed"

  @card:ASG-006 @api @ui @op:Assignment.listShiftRoster
  Scenario: The roster shows spots left
    Given a Shift "Saturday Food Sort" tomorrow with 5 People Needed, 3 Confirmed Assignments, and 1 Cancelled Assignment
    When a coordinator opens the Shift record page
    Then the roster card says 2 spots left
    And it lists the 3 Confirmed people

  @card:ASG-006 @api @ui @op:Assignment.cancelAssignments @op:Assignment.listShiftRoster
  Scenario: Cancel removes a person and opens the spot
    Given a full Shift "Saturday Food Sort" tomorrow with 2 People Needed and Confirmed Assignments for "Ana Ruiz" and "Ben Cole"
    And a coordinator has the Shift record page open with the roster card
    When the coordinator presses Cancel on Ana's line and confirms
    Then Ana's Assignment has Status "Cancelled"
    And the roster card no longer lists Ana and says 1 spot left

  @card:ASG-006 @ui @op:Assignment.assignPeople @negative
  Scenario: The roster card shows plain messages when a call fails
    Given a coordinator has the Shift record page open with the roster card
    When the Apex calls fail in turn with "PW_Error_Asg_Shift_Full", "PW_Error_Not_Found", "PW_Error_Validation", and "PW_Error_Too_Many"
    Then the card shows the message for each label key in plain words

  @card:ASG-006 @ui @op:Assignment.listShiftRoster @bulk
  Scenario: A roster card with 200 people renders and pages
    Given a Shift with 200 Confirmed Assignments
    When a coordinator opens the Shift record page
    Then the roster card renders the first page and can page through all 200

  @card:ASG-006 @ui @a11y
  Scenario: The roster card works by keyboard alone
    Given a coordinator has the Shift record page open with the roster card
    When the coordinator adds and cancels a person using only the keyboard
    Then every control is reachable with visible focus
    And the Jest accessibility check finds no violations
    And the Open in Console link opens Fill a Shift for this shift

  # ---------------------------------------------------------------------------
  # ASG-007 See a person schedule on their record (LWC)
  # ---------------------------------------------------------------------------

  @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
  Scenario: Upcoming shifts show first
    Given a volunteer "Ana Ruiz" with a Confirmed Assignment in 2 days, one in 9 days, and a Completed Assignment 5 days ago
    When a coordinator opens Ana's Contact record page
    Then the schedule card lists the shift in 2 days first, then the one in 9 days
    And the past shift is listed after them under Past

  @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
  Scenario: Past shifts show attended or no-show
    Given a volunteer "Ana Ruiz" with a Completed Assignment 5 days ago with Hours 3.00 and a No Show Assignment 12 days ago
    When a coordinator opens Ana's Contact record page
    Then the schedule card shows the shift 5 days ago as attended with 3 hours
    And the shift 12 days ago as a no-show, in words and with an icon, not color alone

  @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
  Scenario: A person with no shifts says so
    Given a volunteer "Ben Cole" with no Assignments
    When a coordinator opens Ben's Contact record page
    Then the schedule card says Ben has no shifts yet, in plain words

  @card:ASG-007 @ui @op:Assignment.listPersonSchedule @negative
  Scenario: The schedule card shows plain messages when a call fails
    Given a coordinator has a Contact record page open with the schedule card
    When the Apex call fails in turn with "PW_Error_Not_Found" and "PW_Error_Validation"
    Then the card shows the message for each label key in plain words

  @card:ASG-007 @ui @op:Assignment.listPersonSchedule @bulk
  Scenario: A schedule card with 200 shifts renders and pages
    Given a volunteer with 200 Assignments
    When a coordinator opens the volunteer's Contact record page
    Then the schedule card renders the first page and can page through all 200

  @card:ASG-007 @ui @a11y
  Scenario: The schedule card works by keyboard alone
    Given a coordinator has a Contact record page open with the schedule card
    When the coordinator moves between Upcoming and Past using only the keyboard
    Then every control is reachable with visible focus
    And the Jest accessibility check finds no violations
    And the Open in Console link opens #/people/<the Contact Id>/schedule in the Console

  # ---------------------------------------------------------------------------
  # ASG-008 Assign someone with a guided flow (LWC and screen flow)
  # ---------------------------------------------------------------------------

  @card:ASG-008 @api @ui @op:Eligibility.checkEligibility @op:Assignment.assignPeople
  Scenario: The flow assigns an eligible person
    Given an eligible volunteer "Ana Ruiz"
    And an open Shift "Saturday Food Sort" tomorrow with 3 Open Spots
    And a coordinator has the flow PW_Assign_To_Shift open
    When the coordinator picks Ana, picks "Saturday Food Sort" in the shift picker, and presses the blue button on each step
    Then the flow reaches Finish
    And Ana has an Assignment on the shift with Status "Confirmed"

  @card:ASG-008 @api @ui @op:Eligibility.checkEligibility
  Scenario: An ineligible person sees the reason in the flow
    Given a volunteer "Ben Cole" with no Waiver Signature
    And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
    And a coordinator has the flow PW_Assign_To_Shift open
    When the coordinator picks Ben and the shift
    Then the flow step shows the reason for "MissingWaiver" in plain words
    And the flow does not assign Ben
    And Ben has no Assignment on the shift

  @card:ASG-008 @api @ui @op:Eligibility.checkEligibility @op:Assignment.assignPeople
  Scenario: The flow works from a Contact quick action
    Given an eligible volunteer "Ana Ruiz"
    And an open Shift "Saturday Food Sort" tomorrow
    And a coordinator has Ana's Contact record page open
    When the coordinator starts the Assign to Shift quick action and picks the shift
    Then the flow already has Ana as the person
    And after the blue button on each step, Ana has an Assignment on the shift with Status "Confirmed"

  @card:ASG-008 @ui @op:Eligibility.checkEligibility @negative
  Scenario: The flow shows a broken custom check in plain words
    Given an active Eligibility Check whose Check Class throws an error
      """
      Eligibility Check = PW_Eligibility_Check__mdt (PW_Check_Class__c, PW_Active__c = true)
      """
    And a coordinator has the flow PW_Assign_To_Shift open
    When the coordinator picks a person and a shift
    Then the step shows the message for "PW_Error_Elg_Rule_Failed" in plain words
    And the step shows the same way for "PW_Error_Validation", "PW_Error_Too_Many", and "PW_Error_Elg_Unknown_Shift"

  @card:ASG-008 @ui @op:Eligibility.checkEligibility @bulk
  Scenario: The shift picker with 200 shifts renders and pages
    Given 200 open shifts in the next month
    When a coordinator opens the shift picker in the flow
    Then the picker renders the first page and can page through all 200

  @card:ASG-008 @ui @a11y
  Scenario: The assign flow works by keyboard alone
    Given a coordinator has the flow PW_Assign_To_Shift open
    When the coordinator completes it with the required answers only, using only the keyboard
    Then every control is reachable with visible focus
    And the Jest accessibility check finds no violations

  # ---------------------------------------------------------------------------
  # ASG-009 See a person schedule in the Console (screen)
  # ---------------------------------------------------------------------------

  @card:ASG-009 @api @ui @op:Assignment.listPersonSchedule @op:Hours.getHoursTotals
  Scenario: The Console schedule page opens for one person
    Given a volunteer "Ana Ruiz" with a Confirmed Assignment in 2 days and a Completed Assignment 5 days ago with Hours 3.00
    And Ana has 12.00 Lifetime Hours
    When a coordinator opens #/people/<Ana's Contact Id>/schedule in the Console
    Then the page names Ana and shows 12 hours all time
    And Upcoming lists the shift in 2 days, and Past lists the shift 5 days ago as attended with 3 hours

  @card:ASG-009 @ui @op:Assignment.listPersonSchedule @negative
  Scenario: The Console schedule page for an unknown person says so
    Given a coordinator in the Console
    When the coordinator opens #/people/<an Id that is not a Contact>/schedule
    Then the page shows the message for "PW_Error_Not_Found" in plain words
    And a link back to Home

  @card:ASG-009 @ui @a11y
  Scenario: The Console schedule page works by keyboard alone
    Given a coordinator has Ana's schedule page open in the Console
    When the coordinator moves between Upcoming and Past using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # ASG-011 Sign up your group for a shift (portal)
  # ---------------------------------------------------------------------------------------------

  @card:ASG-011 @api @ui @op:Groups.getMyGroup @op:Assignment.claimShiftForMembers @guest
  Scenario: A group leader signs up members of their group for an open shift
    Given "Gia Lopez" leads the Group "Lopez Family" with members "Ana Lopez" and "Ben Lopez", all Active with a Valid waiver
    And "Gia Lopez" is signed in to the portal
    And an open public Shift "Saturday Food Sort" tomorrow with 5 Open Spots
    When Gia opens Sign Up My Group, ticks "Ana Lopez" and "Ben Lopez", and presses Sign up on "Saturday Food Sort"
    Then "Ana Lopez" and "Ben Lopez" each have an Assignment on the shift with Status "Confirmed" and Source "Portal"
    And the page says 2 members are signed up and shows the shift time and place

  @card:ASG-011 @ui @op:Groups.getMyGroup @guest
  Scenario: A volunteer who leads no group is sent to Sign Up for Shifts
    Given an Active volunteer "Ana Ruiz" who leads no group, signed in to the portal
    When Ana opens Sign Up My Group
    Then the page sends her to Sign Up for Shifts
    And the menu shows no Sign Up My Group entry for her

  @card:ASG-011 @ui @op:Assignment.claimShiftForMembers @guest @negative
  Scenario: Group sign-up shows a member's problem on the page
    Given "Gia Lopez" is signed in and has Sign Up My Group open
    And the claimShiftForMembers call fails for "Ben Lopez" with "PW_Error_Asg_Not_Eligible"
    When Gia presses Sign up on a shift for "Ana Lopez" and "Ben Lopez"
    Then the page shows the message for "PW_Error_Asg_Not_Eligible" in plain words next to "Ben Lopez"
    And the page shows the same way for "PW_Error_Asg_Not_Your_Member" and "PW_Error_Not_Found"

  @card:ASG-011 @ui @guest @security
  Scenario: Group sign-up with no session goes to Sign in
    Given no portal session is stored in the browser
    When a person opens Sign Up My Group
    Then the page sends them to Sign in
    And no signed-in operation is called

  # ---------------------------------------------------------------------------------------------
  # ASG-012 Assignment service: keep the staff rating note
  # ---------------------------------------------------------------------------------------------

  @card:ASG-012 @api @op:Assignment.rateAssignments
  Scenario: A staff rating keeps its note
    Given a Completed Assignment for "Ana Ruiz" on a shift that ended yesterday
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rates Ana 5 with note "Great with new people"
    Then Ana's Assignment has Staff Rating 5 and Rating Note "Great with new people"
      """
      Rating Note = PW_Assignment__c.PW_Rating_Note__c
      """
    And a portal user cannot read the Rating Note

  @card:ASG-012 @api @op:Assignment.rateAssignments @negative
  Scenario: A rating note longer than 1,000 characters is refused for that line only
    Given Completed Assignments for "Ana Ruiz" and "Ben Cole" on a shift that ended yesterday
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator rates Ana 4 with a note of 1,001 characters and Ben 4 with note "Steady"
    Then Ana's RecordResult has success false and errorKey "PW_Error_Validation"
    And Ben's Assignment has Staff Rating 4 and Rating Note "Steady"

  @card:ASG-015 @ui
  Scenario: A link to one shift opens its details on the sign-up page
    Given an open public Shift "Monday Sort" on 2027-03-01 with 3 spots left
    And 20 other open public Shifts that day
    When a signed-in volunteer opens the portal at "#/shifts?shift=<Id of Monday Sort>&on=2027-03-01"
    Then the details of "Monday Sort" are open and in view, and its Sign up button has focus
    When a volunteer who is not signed in opens the same link
    Then the portal asks them to sign in first, and after Sign in the details of "Monday Sort" are open, as above

  @card:ASG-015 @ui @negative
  Scenario: A link to a shift that is no longer open says so
    Given a Shift "Monday Sort" on 2027-03-01 that is full
    And 2 other open public Shifts that day
    When a signed-in volunteer opens the portal at "#/shifts?shift=<Id of Monday Sort>&on=2027-03-01"
    Then a note says in plain words that this shift is no longer open
    And the 2 other shifts that day are listed
