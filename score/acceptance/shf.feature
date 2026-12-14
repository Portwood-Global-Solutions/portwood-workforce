@module:shf
Feature: Shift generation
  Programs, roles, and shifts: the New program and New shift schedule wizards, repeating
  schedules that make shifts weeks ahead and skip closed dates, the shift calendar, changing or
  copying many shifts at once, cancelling shifts, and closing a location for a day.

  # ---------------------------------------------------------------------------------------------
  # SHF-001 Shift generation service: programs
  # ---------------------------------------------------------------------------------------------

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft
  Scenario: Save the New program wizard's answers as a draft program with its roles and requirements
    Given a coordinator
      """
      User with the PW_Coordinator permission set group
      """
    And a location "Main Warehouse" and an active requirement "Adult Waiver" of Type "Waiver"
    When the coordinator saves the New program wizard's answers:
      """
      { "draft": {
          "name": "Food Rescue",
          "description": "Sort and pack donated food.",
          "hoursApprover": "Coordinator",
          "roles": [ {
            "name": "Sorter",
            "locationId": "{Main Warehouse}",
            "minimumAge": 16,
            "visibility": "Public",
            "requirementIds": [ "{Adult Waiver}" ],
            "skillIds": [] } ] } }
      """
    Then a Program "Food Rescue" exists with Status "Draft" and Who Approves Hours "Coordinator"
      """
      PW_Program__c (Name, PW_Status__c = Draft, PW_Hours_Approval_Mode__c = Coordinator)
      """
    And the program has one Role "Sorter" with Location "Main Warehouse", Minimum Age 16, and Who Can See It "Public"
      """
      PW_Role__c (PW_Program__c, PW_Location__c, PW_Minimum_Age__c, PW_Visibility__c)
      """
    And the role has one Role Requirement for "Adult Waiver"
      """
      PW_Role_Requirement__c (PW_Role__c, PW_Requirement__c)
      """
    And the answer is a ProgramView with status "Draft", roleCount 1, upcomingShifts 0, openSpots 0, and hoursToDate 0

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft
  Scenario: Saving a draft again changes the same program
    Given a coordinator
    And a Draft program "Food Rescue" with one Role "Sorter"
    When the coordinator saves the draft again with its programId, renamed "Food Rescue Saturdays", and a second role "Driver"
    Then there is still one Program, now named "Food Rescue Saturdays", with Status "Draft"
    And it has two Roles, "Sorter" and "Driver"

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative
  Scenario: Save program draft is refused when the name is blank
    Given a coordinator
    When the coordinator saves a program draft with an empty name and no roles
    Then the call is refused with "PW_Error_Validation"
    And no Program is saved

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative
  Scenario: Save program draft is refused when the end date is before the start date
    Given a coordinator
    When the coordinator saves a program draft "Food Rescue" starting next month and ending this month
    Then the call is refused with "PW_Error_Validation"
    And no Program is saved

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative @security
  Scenario: Save program draft changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
      """
    When that user saves a program draft "Food Rescue" with one role "Sorter"
    Then the call is refused
    And no Program or Role is saved

  @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @bulk
  Scenario: Save a program draft with 200 programs already in the org
    Given a coordinator
    And 200 programs already in the org, each with a role
    When the coordinator saves a program draft "Food Rescue" with two roles, each with one requirement
    Then the program, its two roles, and their two Role Requirements are saved
    And the call stays within 5 SOQL queries, 4 DML statements, and 1500 ms of CPU

  @card:SHF-001 @api @op:ShiftGeneration.publishProgram
  Scenario: Make a program active, ready for shifts
    Given a coordinator
    And a Draft program "Food Rescue" with one Role "Sorter"
    When the coordinator publishes "Food Rescue"
    Then the program's Status is "Active"
    And the answer is a ProgramView with status "Active" and roleCount 1

  @card:SHF-001 @api @op:ShiftGeneration.publishProgram @negative
  Scenario: Publish program is refused: Add at least one role before you publish
    Given a coordinator
    And a Draft program "Food Rescue" with no roles
    When the coordinator publishes "Food Rescue"
    Then the call is refused with "PW_Error_Shf_No_Roles"
    And the program's Status is still "Draft"

  @card:SHF-001 @api @op:ShiftGeneration.publishProgram @negative
  Scenario: Publish program is refused for a program that was deleted
    Given a coordinator
    And a program "Old Program" that was deleted
    When the coordinator publishes "Old Program"
    Then the call is refused with "PW_Error_Not_Found"

  @card:SHF-001 @api @op:ShiftGeneration.listPrograms
  Scenario: Programs with their staffing at a glance (Programs list, wizards' first step)
    Given a coordinator
    And an Active program "Food Rescue" with Roles "Sorter" and "Driver"
    And "Food Rescue" has 3 upcoming shifts with 6 People Needed each, 10 Confirmed Assignments across them, and 42 approved hours so far
    And a Draft program "Garden Days" with no roles
    When the coordinator lists the programs
    Then the answer has 2 ProgramViews
    And "Food Rescue" has status "Active", roleCount 2, upcomingShifts 3, openSpots 8, and hoursToDate 42
    And "Food Rescue" lists its roles "Driver" and "Sorter" by name, each with its Who Can See It
    And "Garden Days" has status "Draft", roleCount 0, upcomingShifts 0, openSpots 0, and no roles

  @card:SHF-001 @api @op:ShiftGeneration.listPrograms
  Scenario: Programs filtered to one chapter
    Given a coordinator
    And a program "North Pantry" in chapter "North" and a program "South Pantry" in chapter "South"
      """
      PW_Program__c.PW_Chapter__c -> PW_Chapter__c by Name
      """
    When the coordinator lists the programs for chapter "North"
    Then the answer has 1 ProgramView, "North Pantry"

  # ---------------------------------------------------------------------------------------------
  # SHF-002 Shift generation service: patterns
  # ---------------------------------------------------------------------------------------------

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern
  Scenario: Show the shifts a schedule would make, with skipped closed dates, before Publish
    Given a coordinator
    And an Active program "Food Rescue" with Role "Sorter" at location "Main Warehouse" in time zone "America/Chicago"
    And a Closed Date at "Main Warehouse" on the third Saturday from next Saturday, with Reason "Holiday"
      """
      PW_Closed_Date__c (PW_Date__c, PW_Location__c, PW_Reason__c)
      """
    When the coordinator previews this schedule:
      """
      { "draft": {
          "roleId": "{Sorter}",
          "rule": "FREQ=WEEKLY;BYDAY=SA",
          "startTime": "09:00",
          "durationMinutes": 180,
          "capacity": 6,
          "locationId": "{Main Warehouse}",
          "startsOn": "<next Saturday>",
          "weeksAhead": 4,
          "skipDates": [],
          "visibility": "Public" } }
      """
    Then the answer has 4 ShiftPreviews, one for each of the next 4 Saturdays, from 9:00 to 12:00 Chicago time with capacity 6
    And the third one has skipped true and a skipReason naming the closed date "Holiday"
    And the other three have skipped false
    And no Shift or Shift Pattern is saved

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern
  Scenario: Dates the coordinator picks to skip are skipped in the preview
    Given a coordinator
    And a Role "Sorter"
    When the coordinator previews a schedule every Saturday for 4 weeks from next Saturday with the second Saturday in skipDates
    Then the second ShiftPreview has skipped true
    And the other three have skipped false

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern @negative
  Scenario: Preview pattern is refused: We couldn't read that repeat pattern. Pick the days again
    Given a coordinator
    And a Role "Sorter"
    When the coordinator previews a schedule with rule "EVERY SOMETIMES"
    Then the call is refused with "PW_Error_Shf_Bad_Rule"

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern @negative
  Scenario: Preview pattern is refused: That schedule makes too many shifts at once. Pick fewer weeks
    Given a coordinator
    And a Role "Sorter"
    When the coordinator previews a schedule with rule "FREQ=DAILY" for 104 weeks ahead
    Then the call is refused with "PW_Error_Shf_Too_Many_Shifts"

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern @negative
  Scenario: Preview pattern is refused when a shift has no length or no people
    Given a coordinator
    And a Role "Sorter"
    When the coordinator previews a weekly Saturday schedule with durationMinutes 0 and capacity 0
    Then the call is refused with "PW_Error_Validation"

  @card:SHF-002 @api @op:ShiftGeneration.previewPattern @negative @security
  Scenario: Preview pattern shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
    And a Role "Sorter"
    When that user previews a weekly Saturday schedule for "Sorter"
    Then the call is refused
    And no Shift or Shift Pattern is saved

  @card:SHF-002 @api @op:ShiftGeneration.publishPattern
  Scenario: Save a schedule and generate its shifts for the weeks ahead
    Given a coordinator
    And a Role "Sorter" at location "Main Warehouse"
    And a Closed Date at "Main Warehouse" on the third Saturday from next Saturday
    When the coordinator publishes a schedule every Saturday from 9:00 for 180 minutes, 6 people, starting next Saturday, 4 weeks ahead
    Then a Shift Pattern exists for "Sorter" with Repeat Rule "FREQ=WEEKLY;BYDAY=SA", Start Time 9:00, Length 180, People Needed 6, Weeks Ahead 4, and Active true
      """
      PW_Shift_Pattern__c (PW_Role__c, PW_Recurrence_Rule__c, PW_Start_Time__c, PW_Duration_Minutes__c, PW_Capacity__c,
      PW_Starts_On__c, PW_Generate_Weeks_Ahead__c, PW_Location__c, PW_Active__c, PW_Generated_Through__c)
      """
    And 3 Shifts exist for "Sorter", each linked to the pattern, with Status "Open", People Needed 6, and Location "Main Warehouse"
      """
      PW_Shift__c (PW_Role__c, PW_Shift_Pattern__c, PW_Start__c, PW_End__c, PW_Capacity__c, PW_Status__c = Open, PW_Location__c)
      """
    And no Shift is made on the closed date
    And the pattern's Shifts Made Through is the last of the 4 Saturdays
    And the answer is a GenerationResult with created 3, skipped 1, and firstShiftId the next Saturday's shift

  @card:SHF-002 @api @op:ShiftGeneration.publishPattern
  Scenario: A schedule for an event puts the event on the pattern and on every shift it makes
    Given a coordinator
    And a Role "Sorter" and a Published Event "Spring Food Drive" on the next two Saturdays
    When the coordinator publishes a schedule for "Spring Food Drive" every Saturday from 9:00 for 180 minutes, 6 people, starting next Saturday, 2 weeks ahead
    Then the Shift Pattern for "Sorter" has Event "Spring Food Drive"
      """
      PW_Shift_Pattern__c.PW_Event__c -> PW_Event__c by Name
      """
    And both Shifts it made have Event "Spring Food Drive"
      """
      PW_Shift__c.PW_Event__c -> PW_Event__c by Name
      """
    And a schedule published with no event leaves Event blank on the pattern and its shifts

  @card:SHF-002 @api @op:ShiftGeneration.publishPattern @negative
  Scenario: Publish pattern is refused for an unreadable rule and saves nothing
    Given a coordinator
    And a Role "Sorter"
    When the coordinator publishes a schedule with rule "FREQ=WEEKLY;BYDAY=XX"
    Then the call is refused with "PW_Error_Shf_Bad_Rule"
    And no Shift or Shift Pattern is saved

  @card:SHF-002 @api @op:ShiftGeneration.generateShifts @system
  Scenario: Nightly, extend each active pattern so it always has shifts the set number of weeks ahead
    Given an active Shift Pattern for "Sorter" every Saturday, 4 Weeks Ahead, with shifts made through the Saturday 3 weeks from now
    And an inactive Shift Pattern for "Driver" every Sunday, 4 Weeks Ahead, with shifts made through next Sunday
    When the system generates shifts for both patterns
    Then "Sorter" gains one Shift, on the Saturday 4 weeks from now, and its Shifts Made Through moves to that day
    And "Driver" gains no Shift
    And running the generation again the same night makes no more shifts
    And the answer has a GenerationResult for "Sorter" with created 1

  @card:SHF-002 @api @op:ShiftGeneration.generateShifts @system
  Scenario: The nightly generation skips a closed date added after the pattern was made
    Given an active Shift Pattern for "Sorter" at "Main Warehouse" every Saturday, 4 Weeks Ahead, made through the Saturday 3 weeks from now
    And a Closed Date at "Main Warehouse" on the Saturday 4 weeks from now
    When the system generates shifts for that pattern
    Then no Shift is made on the closed date
    And the answer has a GenerationResult with created 0 and skipped 1

  @card:SHF-002 @api @op:ShiftGeneration.generateShifts @system @negative
  Scenario: Generate shifts is refused for more than 200 patterns
    Given 201 active Shift Patterns
    When the system generates shifts for all 201 patterns in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Shift is created

  @card:SHF-002 @api @op:ShiftGeneration.generateShifts @system @bulk
  Scenario: Generate shifts for 200 patterns in one call
    Given 200 active weekly Shift Patterns, each 4 Weeks Ahead and made through 3 weeks from now
    When the system generates shifts for all 200 patterns in one call
    Then each pattern gains one Shift
    And the answer has 200 GenerationResults, each with created 1
    And the call stays within 4 SOQL queries, 2 DML statements, 8000 ms of CPU, and 20000 rows

  @card:SHF-002 @api @op:ShiftGeneration.generateShifts @system @bulk
  Scenario: The nightly shift generation job extends 50 patterns in one batch
    Given 50 active weekly Shift Patterns, each 4 Weeks Ahead and made through 3 weeks from now
      """
      Job = PW_ShiftGenerationJob (nightly 00:30, batch size 50), registered in the job catalog
      """
    When PW_ShiftGenerationJob runs one batch of 50 patterns
    Then each pattern gains one Shift and its Shifts Made Through moves forward one week
    And the batch stays within the budget of ShiftGeneration.generateShifts: 4 SOQL queries, 2 DML statements, 8000 ms of CPU, and 20000 rows

  # ---------------------------------------------------------------------------------------------
  # SHF-003 Shift generation service: calendar
  # ---------------------------------------------------------------------------------------------

  @card:SHF-003 @api @op:ShiftGeneration.createShift
  Scenario: Make one shift by hand
    Given a coordinator
    And a Role "Sorter" in program "Food Rescue", a location "Main Warehouse", and a lead volunteer "Ben Cole"
    When the coordinator makes a shift:
      """
      { "draft": {
          "roleId": "{Sorter}",
          "startsAt": "<tomorrow 09:00 local>",
          "endsAt": "<tomorrow 12:00 local>",
          "capacity": 5,
          "locationId": "{Main Warehouse}",
          "visibility": "Volunteers Only",
          "leadContactId": "{Ben Cole}" } }
      """
    Then a Shift exists for "Sorter" tomorrow from 9:00 to 12:00 with People Needed 5, Status "Open", Who Can See It "Volunteers Only", and Lead Volunteer "Ben Cole"
      """
      PW_Shift__c (PW_Role__c, PW_Start__c, PW_End__c, PW_Capacity__c, PW_Status__c, PW_Visibility__c, PW_Lead_Contact__c, PW_Location__c)
      """
    And the answer is a ShiftView with roleName "Sorter", programName "Food Rescue", filled 0, openSpots 5, locationName "Main Warehouse", and leadName "Ben Cole"

  @card:SHF-003 @api @op:ShiftGeneration.createShift @negative
  Scenario: Create shift is refused: This shift ends before it starts
    Given a coordinator
    And a Role "Sorter"
    When the coordinator makes a shift for "Sorter" tomorrow starting at 12:00 and ending at 9:00
    Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
    And no Shift is saved

  @card:SHF-003 @api @op:ShiftGeneration.createShift @negative
  Scenario: Create shift is refused when nobody is needed
    Given a coordinator
    And a Role "Sorter"
    When the coordinator makes a shift for "Sorter" tomorrow from 9:00 to 12:00 with capacity 0
    Then the call is refused with "PW_Error_Validation"
    And no Shift is saved

  @card:SHF-003 @api @op:ShiftGeneration.createShift @negative @security
  Scenario: Create shift changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
    And a Role "Sorter"
    When that user makes a shift for "Sorter" tomorrow from 9:00 to 12:00
    Then the call is refused
    And no Shift is saved

  @card:SHF-003 @api @op:ShiftGeneration.createShift @bulk
  Scenario: Make a shift with 200 shifts already on the role
    Given a coordinator
    And a Role "Sorter" with 200 shifts already
    When the coordinator makes one more shift for "Sorter"
    Then the role has 201 shifts
    And the call stays within 3 SOQL queries, 1 DML statement, and 500 ms of CPU

  @card:SHF-003 @api @op:ShiftGeneration.listCalendar
  Scenario: Shifts for the calendar, colored by fill rate on the screen
    Given a coordinator
    And programs "Food Rescue" and "Garden Days"
    And these shifts this week:
      | Shift       | Program     | Role   | Day      | People Needed | Confirmed | Status    |
      | Sat Sort    | Food Rescue | Sorter | Saturday | 6             | 6         | Full      |
      | Sun Sort    | Food Rescue | Sorter | Sunday   | 6             | 2         | Open      |
      | Wed Weeding | Garden Days | Weeder | Wednesday| 4             | 0         | Open      |
    And a "Food Rescue" shift next month
    When the coordinator asks for this week's calendar for "Food Rescue"
    Then the answer has 2 ShiftViews: "Sat Sort" with filled 6 and openSpots 0 and status "Full", and "Sun Sort" with filled 2 and openSpots 4
    And neither "Wed Weeding" nor next month's shift is in the answer

  @card:SHF-003 @api @op:ShiftGeneration.listCalendar @negative
  Scenario: The calendar is refused when the range ends before it starts
    Given a coordinator
    When the coordinator asks for the calendar from next Monday to last Monday
    Then the call is refused with "PW_Error_Validation"

  @card:SHF-003 @api @op:ShiftGeneration.listCalendar @bulk
  Scenario: A month with 200 shifts loads inside the budget
    Given a coordinator
    And 200 shifts this month across 4 programs, each with Assignments
    When the coordinator asks for this month's calendar
    Then the answer has 200 ShiftViews
    And the call stays within 2 SOQL queries, 0 DML statements, 1500 ms of CPU, and 5000 rows

  @card:SHF-003 @api @op:ShiftGeneration.updateShifts
  Scenario: Change time, place, capacity, role, or visibility for many shifts at once (also drag to reschedule)
    Given a coordinator
    And three "Sorter" shifts next week from 9:00 to 12:00 with People Needed 6 at "Main Warehouse"
    And a volunteer "Ana Ruiz" with a Confirmed Assignment on the first of them
    And a location "North Warehouse"
    When the coordinator changes all three shifts at once:
      """
      { "change": { "shiftIds": ["{Shift 1}", "{Shift 2}", "{Shift 3}"], "moveMinutes": 60, "capacity": 8, "locationId": "{North Warehouse}" } }
      """
    Then each of the three shifts runs from 10:00 to 13:00 with People Needed 8 at "North Warehouse"
    And their Role and Who Can See It are unchanged
    And a "Shift changed" email (PW_Shift_Changed) is queued for Ana
    And the answer has 3 ShiftViews with the new times, capacity 8, and locationName "North Warehouse"

  @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
  Scenario: Update shifts is refused: More people are already signed up than that. Raise the number or move people first
    Given a coordinator
    And a shift "Sat Sort" with People Needed 6 and 5 Confirmed Assignments
    When the coordinator sets People Needed on "Sat Sort" to 4
    Then the call is refused with "PW_Error_Shf_Capacity_Below_Filled"
    And "Sat Sort" still has People Needed 6

  @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
  Scenario: Update shifts is refused when a new length would end a shift before it starts
    Given a coordinator
    And a shift "Sat Sort" from 9:00 to 12:00
    When the coordinator sets the length of "Sat Sort" to -30 minutes
    Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
    And "Sat Sort" still runs from 9:00 to 12:00

  @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
  Scenario: Update shifts is refused for more than 200 shifts
    Given a coordinator
    And 201 shifts
    When the coordinator moves all 201 shifts by 60 minutes in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no shift moves

  @card:SHF-003 @api @op:ShiftGeneration.updateShifts @bulk
  Scenario: Change 200 shifts in one call
    Given a coordinator
    And 200 shifts next month with People Needed 6, each with one Confirmed Assignment
    When the coordinator sets People Needed to 10 on all 200 shifts in one call
    Then each of the 200 shifts has People Needed 10
    And the call stays within 4 SOQL queries, 2 DML statements, and 2500 ms of CPU

  @card:SHF-003 @api @op:ShiftGeneration.copyShifts
  Scenario: Copy shifts to new dates
    Given a coordinator
    And three "Sorter" shifts this week, Saturday 9:00 to 12:00, Sunday 9:00 to 12:00, and Monday 13:00 to 16:00, each with People Needed 6 and Confirmed Assignments
    When the coordinator copies the three shifts 7 days ahead, 2 times
      """
      { "request": { "sourceShiftIds": ["{Sat}", "{Sun}", "{Mon}"], "offsetDays": 7, "copies": 2 } }
      """
    Then 6 new Shifts exist: the same three, one week later and two weeks later, at the same local times
    And each copy keeps Role, People Needed, Location, and Who Can See It, with Status "Open"
    And no Assignment is copied
    And the answer has 6 ShiftViews, each with filled 0

  @card:SHF-003 @api @op:ShiftGeneration.copyShifts
  Scenario: A copy that lands on a closed date is not made
    Given a coordinator
    And a "Sorter" shift this Saturday at "Main Warehouse"
    And a Closed Date at "Main Warehouse" next Saturday
    When the coordinator copies the shift 7 days ahead, 2 times
    Then one new Shift exists, two Saturdays from now
    And no Shift is made on the closed date

  @card:SHF-003 @api @op:ShiftGeneration.copyShifts @negative
  Scenario: Copy shifts is refused when it would make too many shifts
    Given a coordinator
    And 200 shifts this week
    When the coordinator copies all 200 shifts 7 days ahead, 52 times
    Then the call is refused with "PW_Error_Shf_Too_Many_Shifts"
    And no Shift is created

  @card:SHF-003 @api @op:ShiftGeneration.copyShifts @negative
  Scenario: Copy shifts is refused for more than 200 source shifts
    Given a coordinator
    And 201 shifts this week
    When the coordinator copies all 201 shifts 7 days ahead, once
    Then the call is refused with "PW_Error_Too_Many"
    And no Shift is created

  @card:SHF-003 @api @op:ShiftGeneration.copyShifts @bulk
  Scenario: Copy 200 shifts in one call
    Given a coordinator
    And 200 shifts this week
    When the coordinator copies all 200 shifts 7 days ahead, once
    Then 200 new Shifts exist one week later
    And the call stays within 3 SOQL queries, 1 DML statement, and 2500 ms of CPU

  @card:SHF-003 @api @op:ShiftGeneration.cancelShifts
  Scenario: Cancel shifts, tell everyone on them, and offer open shifts in the same role
    Given a coordinator
    And a "Sorter" shift "Sat Sort" this Saturday with Confirmed Assignments for "Ana Ruiz" and "Ben Cole"
    And a Cancelled Assignment for "Cara Diaz" on "Sat Sort"
    And an open "Sorter" shift "Sun Sort" this Sunday with 3 Open Spots
    When the coordinator cancels "Sat Sort":
      """
      { "request": { "shiftIds": ["{Sat Sort}"], "reason": "The truck broke down.", "offerAlternatives": true } }
      """
    Then "Sat Sort" has Status "Cancelled" and Cancel Reason "The truck broke down."
      """
      PW_Shift__c.PW_Status__c = Cancelled, PW_Shift__c.PW_Cancel_Reason__c
      """
    And Ana's and Ben's Assignments have Status "Cancelled", Cancelled On now, and Cancel Reason "The truck broke down."
      """
      PW_Assignment__c.PW_Status__c, PW_Cancelled_On__c, PW_Cancel_Reason__c
      """
    And a "Shift cancelled" email (PW_Shift_Cancelled) is queued for Ana and for Ben, each offering "Sun Sort": its findLink opens the portal's open shifts with ?shift=<the Id of "Sun Sort">
    And no email is queued for Cara
    And the answer is a CancelOutcome with shiftsCancelled 1, eventsCancelled 0, peopleNotified 2, and attendeesNotified 0

  @card:SHF-003 @api @op:ShiftGeneration.cancelShifts
  Scenario: Cancel shifts without offering other shifts
    Given a coordinator
    And a "Sorter" shift "Sat Sort" with a Confirmed Assignment for "Ana Ruiz"
    And an open "Sorter" shift "Sun Sort"
    When the coordinator cancels "Sat Sort" with reason "Snow" and offerAlternatives false
    Then a "Shift cancelled" email (PW_Shift_Cancelled) is queued for Ana that offers no other shift

  @card:SHF-003 @api @op:ShiftGeneration.cancelShifts @negative
  Scenario: Cancel shifts is refused for more than 200 shifts
    Given a coordinator
    And 201 shifts
    When the coordinator cancels all 201 shifts in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no shift is cancelled and no email is queued

  @card:SHF-003 @api @op:ShiftGeneration.cancelShifts @bulk
  Scenario: Cancel 200 shifts in one call
    Given a coordinator
    And 200 shifts next week, each with one Confirmed Assignment
    When the coordinator cancels all 200 shifts with reason "Building closed" in one call
    Then each of the 200 shifts and its Assignment has Status "Cancelled"
    And 200 "Shift cancelled" emails (PW_Shift_Cancelled) are queued
    And the call stays within 6 SOQL queries, 3 DML statements, and 4000 ms of CPU

  @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay
  Scenario: Cancel every shift and event at a location for one day and notify everyone affected
    Given a coordinator
    And at "Main Warehouse" this Saturday: two shifts with 3 Confirmed Assignments between them, and a Published event "Open House" with 2 Registered registrations
    And at "North Warehouse" this Saturday: one shift with 1 Confirmed Assignment
    And at "Main Warehouse" this Sunday: one shift with 1 Confirmed Assignment
    When the coordinator closes "Main Warehouse" for this Saturday:
      """
      { "request": { "locationId": "{Main Warehouse}", "day": "<this Saturday>", "reason": "Ice storm" } }
      """
    Then both Saturday shifts at "Main Warehouse" have Status "Cancelled" and Cancel Reason "Ice storm"
    And their 3 Assignments have Status "Cancelled"
    And the event "Open House" has Status "Cancelled"
      """
      PW_Event__c.PW_Status__c = Cancelled
      """
    And their 2 Registrations have Status "Cancelled"
    And a "Location closed" email (PW_Location_Closed) is queued for each of the 3 people and each of the 2 registrants
    And the "North Warehouse" shift and the Sunday shift are unchanged
    And the answer is a CancelOutcome with shiftsCancelled 2, eventsCancelled 1, peopleNotified 3, and attendeesNotified 2

  @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @negative
  Scenario: Closing a location that was deleted is refused
    Given a coordinator
    And a location "Old Warehouse" that was deleted
    When the coordinator closes "Old Warehouse" for this Saturday with reason "Ice storm"
    Then the call is refused with "PW_Error_Not_Found"

  @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @negative
  Scenario: Closing a location for a day is refused without a reason
    Given a coordinator
    And a location "Main Warehouse" with shifts this Saturday
    When the coordinator closes "Main Warehouse" for this Saturday with an empty reason
    Then the call is refused with "PW_Error_Validation"
    And no shift is cancelled

  @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @bulk
  Scenario: Close a location for a day with 200 people on its shifts
    Given a coordinator
    And at "Main Warehouse" this Saturday: 10 shifts with 200 Confirmed Assignments between them
    When the coordinator closes "Main Warehouse" for this Saturday with reason "Ice storm"
    Then all 10 shifts and all 200 Assignments have Status "Cancelled"
    And 200 "Location closed" emails (PW_Location_Closed) are queued
    And the call stays within 8 SOQL queries, 4 DML statements, and 6000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # SHF-004 Start a new program (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram
  Scenario: A coordinator publishes a program with one role
    Given a coordinator has the Console open on New Program
      """
      {{org}}/lightning/n/PW_Console#/programs/new
      """
    When the coordinator names the program "Food Rescue", adds the role "Sorter", and presses only the blue button through to Publish
    Then the review step read back the program name and the role "Sorter" before Publish
    And a Program "Food Rescue" exists with Status "Active" and one Role "Sorter"
    And the Programs list shows "Food Rescue" as Active
    And the wizard shows what to do next as blue buttons, such as making a schedule

  @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram @negative
  Scenario: A program with no roles cannot be published
    Given a coordinator has the Console open on New Program
    When the coordinator names the program "Food Rescue", adds no role, and presses Publish on the review step
    Then the step shows the message for "PW_Error_Shf_No_Roles"
    And the wizard goes back to the Roles step
    And no Active program "Food Rescue" exists

  @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft
  Scenario: Stop keeps the program as a draft
    Given a coordinator has the Console open on New Program
    And the coordinator named the program "Food Rescue" and added the role "Sorter"
    When the coordinator presses the red Stop button
    Then a Program "Food Rescue" exists with Status "Draft" and one Role "Sorter"
    And the Programs list shows "Food Rescue" as Draft
    And opening it again reopens the wizard with "Food Rescue" and "Sorter" filled in
    And Back on each step is a plain link

  @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @negative
  Scenario: A blank program name is caught on the step
    Given a coordinator has the Console open on New Program
    When the coordinator leaves the program name empty and presses the blue button
    Then the step shows the message for "PW_Error_Validation" next to the name
    And the wizard stays on the About this program step

  @card:SHF-004 @api @ui @op:ShiftGeneration.publishProgram @negative
  Scenario: Publishing a program someone deleted says so
    Given a coordinator has a Draft program "Food Rescue" open in the New Program wizard
    And another coordinator deletes "Food Rescue"
    When the coordinator presses Publish on the review step
    Then the step shows the message for "PW_Error_Not_Found"

  @card:SHF-004 @ui @op:ShiftGeneration.listPrograms @bulk
  Scenario: A list of 200 programs stays usable
    Given a coordinator has the Console open on Programs
    And the org has 200 programs
    When the Programs list loads
    Then it shows the programs a page at a time, sorted by name
    And the coordinator can reach every page and every row with the keyboard alone

  @card:SHF-004 @ui @a11y
  Scenario: New Program works with the keyboard alone
    Given a coordinator has the Console open on New Program
    When the coordinator makes a program with one role using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And every button has words and an icon
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # SHF-005 Plan a recurring schedule (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:SHF-005 @api @ui @op:ShiftGeneration.listPrograms @op:ShiftGeneration.previewPattern @op:ShiftGeneration.publishPattern
  Scenario: A coordinator publishes a weekly schedule and sees its first shifts
    Given an Active program "Food Rescue" with Role "Sorter" at "Main Warehouse"
    And a coordinator has the Console open on New Schedule
      """
      {{org}}/lightning/n/PW_Console#/schedules/new
      """
    When the coordinator picks "Food Rescue" and "Sorter", picks Saturday from 9:00 to 12:00 with 6 people for 8 weeks, and presses only the blue button through to Publish
    Then the Role step offered only the roles of "Food Rescue", from the program list
    And the Preview step listed the first eight Saturdays before Publish
    And the review step read back "Every Saturday, 9 a.m. to noon, 6 people each" before Publish
    And a Shift Pattern for "Sorter" exists with Weeks Ahead 8
    And 8 Open Shifts exist for "Sorter" on the next 8 Saturdays
    And the screen shows the first shifts, with a link to the calendar

  @card:SHF-005 @api @ui @op:EventRegistration.listEvents @op:ShiftGeneration.publishPattern
  Scenario: A schedule made for an event puts its shifts on the event
    Given an Active program "Food Rescue" with Role "Sorter"
    And a Published Event "Spring Food Drive" on the next two Saturdays
    And a coordinator has the Console open on New Schedule
    When the coordinator picks "Food Rescue" and "Sorter", picks "Spring Food Drive" on the optional Which event step, picks Saturday from 9:00 to 12:00 with 6 people for 2 weeks, and publishes
    Then the review step read back the event's name before Publish
    And 2 Open Shifts exist for "Sorter", each with Event "Spring Food Drive"
    And skipping the Which event step makes shifts with no event

  @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern
  Scenario: Closed dates are skipped in the preview
    Given an Active program "Food Rescue" with Role "Sorter" at "Main Warehouse"
    And a Closed Date at "Main Warehouse" on the third Saturday from next Saturday, with Reason "Holiday"
    And a coordinator has the Console open on New Schedule
    When the coordinator picks "Sorter", Saturday 9:00 to 12:00 for 4 weeks, and reaches the Preview step
    Then the Preview lists 4 Saturdays
    And the third one is marked as skipped, with the words "Holiday", not only a color
    And after Publish no Shift exists on that Saturday

  @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
  Scenario: A schedule with no days cannot be published
    Given an Active program "Food Rescue" with Role "Sorter"
    And a coordinator has the Console open on New Schedule
    When the coordinator picks "Sorter", picks no day, and presses the blue button on the When step
    Then the step shows the message for "PW_Error_Shf_Bad_Rule"
    And the wizard stays on the When step
    And no Shift Pattern or Shift is saved

  @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
  Scenario: A schedule that makes too many shifts says to pick fewer weeks
    Given an Active program "Food Rescue" with Role "Sorter"
    And a coordinator has the Console open on New Schedule
    When the coordinator picks every day of the week for 104 weeks and reaches the Preview step
    Then the step shows the message for "PW_Error_Shf_Too_Many_Shifts"
    And no Shift Pattern or Shift is saved

  @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
  Scenario: A schedule with no people needed is caught on the step
    Given an Active program "Food Rescue" with Role "Sorter"
    And a coordinator has the Console open on New Schedule
    When the coordinator sets the number of people to 0 and presses the blue button
    Then the step shows the message for "PW_Error_Validation"

  @card:SHF-005 @api @ui @op:Setup.saveWizardDraft
  Scenario: Stop on the schedule wizard keeps the answers
    Given an Active program "Food Rescue" with Role "Sorter"
    And a coordinator has the Console open on New Schedule with "Sorter" and Saturday 9:00 to 12:00 picked
    When the coordinator presses the red Stop button
    Then no Shift Pattern or Shift is saved
    And a Wizard Draft is saved for the schedule wizard through Setup.saveWizardDraft
    And Home lists the unfinished schedule
    And opening it reopens the wizard with "Sorter" and Saturday 9:00 to 12:00 filled in

  @card:SHF-005 @ui @op:ShiftGeneration.previewPattern @bulk
  Scenario: A preview of 200 shifts stays usable
    Given an Active program "Food Rescue" with Role "Sorter"
    And a coordinator has the Console open on New Schedule
    When the coordinator picks Monday through Friday for 40 weeks and reaches the Preview step
    Then the Preview shows the 200 shifts a page at a time, in date order
    And the coordinator can reach every page with the keyboard alone

  @card:SHF-005 @ui @a11y
  Scenario: New Schedule works with the keyboard alone
    Given a coordinator has the Console open on New Schedule
    When the coordinator makes a weekly schedule using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And picked days are shown in words, not only by color
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # SHF-006 Manage shifts on the calendar (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:SHF-006 @api @ui @op:ShiftGeneration.listCalendar @op:ShiftGeneration.copyShifts
  Scenario: A coordinator copies last week to next week
    Given three "Sorter" shifts last week on Monday, Wednesday, and Saturday, each with People Needed 6
    And a coordinator has the Console open on the Calendar on last week
      """
      {{org}}/lightning/n/PW_Console#/calendar
      """
    When the coordinator picks the three shifts and copies them 14 days ahead
    Then three new Open shifts exist next week on Monday, Wednesday, and Saturday at the same times with People Needed 6
    And the Calendar on next week shows them, each with 0 of 6 filled

  @card:SHF-006 @api @ui @op:ShiftGeneration.cancelShifts
  Scenario: Cancelling a shift tells the people on it
    Given a "Sorter" shift "Sat Sort" this Saturday with Confirmed Assignments for "Ana Ruiz" and "Ben Cole"
    And a coordinator has the Console open on the Calendar on this week
    When the coordinator opens "Sat Sort", clicks Cancel shift, types the reason "The truck broke down.", and confirms
    Then the screen says the shift was cancelled and 2 people were told
    And "Sat Sort" shows as Cancelled on the Calendar, in words and not only by color
    And a "Shift cancelled" email (PW_Shift_Cancelled) is queued for Ana and for Ben

  @card:SHF-006 @api @ui @op:ShiftGeneration.updateShifts
  Scenario: A coordinator changes a shift's time and spots in the side panel
    Given a "Sorter" shift "Sat Sort" this Saturday from 9:00 to 12:00 with People Needed 6 and 2 Confirmed Assignments
    And a coordinator has the Console open on the Calendar on this week
    When the coordinator opens "Sat Sort", moves it to 10:00 to 13:00, sets 8 spots, and saves
    Then "Sat Sort" shows from 10:00 to 13:00 with 2 of 8 filled
    And a "Shift changed" email (PW_Shift_Changed) is queued for the 2 people on it

  @card:SHF-006 @api @ui @op:ShiftGeneration.createShift @negative
  Scenario: A shift that ends before it starts is caught on the step
    Given a coordinator has the Console open on the Calendar
    When the coordinator adds a shift for tomorrow from 12:00 to 9:00 and saves
    Then the step shows the message for "PW_Error_Shf_Ends_Before_Start"
    And no Shift is saved

  @card:SHF-006 @api @ui @op:ShiftGeneration.updateShifts @negative
  Scenario: Lowering spots below the people signed up says what to do
    Given a "Sorter" shift "Sat Sort" with People Needed 6 and 5 Confirmed Assignments
    And a coordinator has the Console open on the Calendar
    When the coordinator opens "Sat Sort", sets 4 spots, and saves
    Then the step shows the message for "PW_Error_Shf_Capacity_Below_Filled"
    And "Sat Sort" still shows 5 of 6 filled

  @card:SHF-006 @api @ui @op:ShiftGeneration.copyShifts @negative
  Scenario: Copying too many shifts at once says to pick fewer
    Given 200 shifts this week
    And a coordinator has the Console open on the Calendar on this week
    When the coordinator picks all 200 shifts and copies them every week for a year
    Then the step shows the message for "PW_Error_Shf_Too_Many_Shifts"
    And no Shift is created

  @card:SHF-006 @api @ui @op:ShiftGeneration.updateShifts @negative
  Scenario: Changing more than 200 shifts at once says to pick fewer
    Given 201 shifts this month
    And a coordinator has the Console open on the Calendar on this month
    When the coordinator picks all 201 shifts and moves them an hour later
    Then the step shows the message for "PW_Error_Too_Many"
    And no shift moves

  @card:SHF-006 @api @ui @op:ShiftGeneration.listCalendar @negative
  Scenario: A calendar range that ends before it starts is caught
    Given a coordinator has the Console open on the Calendar
    When the coordinator sets the list's dates from next Monday to last Monday
    Then the step shows the message for "PW_Error_Validation"

  @card:SHF-006 @ui @op:ShiftGeneration.listCalendar @bulk
  Scenario: A month with 200 shifts stays usable on the calendar
    Given 200 shifts this month
    And a coordinator has the Console open on the Calendar
    When the coordinator switches to the month list
    Then the list shows the shifts a page at a time, sorted by start
    And each shift shows its fill as words and numbers, such as "4 of 6 filled", not only a color
    And the coordinator can reach every page and every shift with the keyboard alone

  @card:SHF-006 @ui @a11y
  Scenario: The Calendar works with the keyboard alone
    Given a coordinator has the Console open on the Calendar
    When the coordinator opens a shift, changes its spots, and copies it using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And moving a shift to another day works without dragging
    And axe finds no WCAG 2.1 AA violations on the calendar, the side panel, or the Close for a day box

  # ---------------------------------------------------------------------------------------------
  # SHF-007 Shift generation service: open shifts
  # ---------------------------------------------------------------------------------------------

  @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest
  Scenario: Open shifts for the portal's Sign Up for Shifts page
    Given an Active program "Food Rescue" with a Public Role "Sorter" at "Main Warehouse"
    And "Sorter" has these shifts:
      | Shift      | Starts       | Status    | People Needed | Confirmed | Who Can See It  |
      | Sat Sort   | next Sat 9am | Open      | 6             | 2         | Same as Role    |
      | Sun Sort   | next Sun 9am | Open      | 6             | 0         | Public          |
      | Full Sort  | next Sat 1pm | Full      | 2             | 2         | Public          |
      | Gone Sort  | next Mon 9am | Cancelled | 6             | 0         | Public          |
      | Past Sort  | yesterday    | Open      | 6             | 1         | Public          |
      | Team Sort  | next Tue 9am | Open      | 6             | 0         | Volunteers Only |
      | Quiet Sort | next Wed 9am | Open      | 6             | 0         | Invite Only     |
    And "Sorter" has an Open-Ended (drop-in) Public shift "Drop Sort" next Thursday at 9am with no People Needed
    And a Draft program "Garden Days" with a Public Role "Weeder" and an Open shift next Saturday
    When a person with no session lists open shifts
    Then the answer has 3 OpenShiftViews, "Sat Sort", "Sun Sort", then "Drop Sort", soonest first
    And "Sat Sort" has roleName "Sorter", programName "Food Rescue", locationName "Main Warehouse", and spotsLeft 4
    And "Drop Sort" has spotsLeft null, because a drop-in shift has no limit
    And no answer names a person booked on a shift or a shift lead

  @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @security
  Scenario: A shift set to Same as Role follows its role, and its role follows the program
    Given an Active program "Food Rescue" with Who Can See It "Volunteers Only"
    And a Role "Sorter" in it with Who Can See It "Same as Program"
    And an Open shift next Saturday for "Sorter" with Who Can See It "Same as Role"
    When a person with no session lists open shifts
    Then the answer has no OpenShiftViews
    And after the program is set to "Public", the same call lists the shift

  @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest
  Scenario: Open shifts filtered by program, chapter, and dates
    Given Active programs "North Pantry" in chapter "North" and "South Pantry" in chapter "South", each with a Public Role and an Open shift next Saturday and in five weeks
    When a person with no session lists open shifts for program "North Pantry" from today to two weeks ahead
    Then the answer has 1 OpenShiftView, the "North Pantry" shift next Saturday
    And listing for chapter "South" with no dates gives both "South Pantry" shifts, the next 60 days by default

  @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @negative
  Scenario: List open shifts is refused for a range that ends before it starts
    When a person with no session lists open shifts from next Monday to last Monday
    Then the call is refused with "PW_Error_Validation"
    And the answer gives the labelKey and plain words, and no stack trace or field names

  @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @bulk
  Scenario: Open shifts with 250 public shifts ahead stays within budget
    Given an Active program "Food Rescue" with a Public Role and 250 Open shifts over the next 60 days
    When a person with no session lists open shifts
    Then the answer has the first 200 OpenShiftViews, soonest first
    And the call uses at most 2 SOQL queries and 1500 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # SHF-009 Shift generation service: locations
  # ---------------------------------------------------------------------------------------------

  @card:SHF-009 @api @op:ShiftGeneration.listLocations
  Scenario: Locations to pick from, active ones first and then by name
    Given a coordinator
    And active locations "Main Warehouse" and "Eastside Pantry" and an inactive location "Old Warehouse"
      """
      PW_Location__c (Name, PW_Active__c)
      """
    When the coordinator lists the locations
    Then the answer is 3 LocationSummaries in this order: "Eastside Pantry", "Main Warehouse", "Old Warehouse"
    And "Old Warehouse" has active false and the others have active true
    And each LocationSummary has only locationId, name, and active

  @card:SHF-009 @api @op:ShiftGeneration.listLocations
  Scenario: Locations filtered to one chapter
    Given a coordinator
    And a location "North Pantry" in chapter "North" and a location "South Pantry" in chapter "South"
      """
      PW_Location__c.PW_Chapter__c -> PW_Chapter__c by Name
      """
    When the coordinator lists the locations for chapter "North"
    Then the answer is 1 LocationSummary, "North Pantry"

  @card:SHF-009 @api @op:ShiftGeneration.listLocations @bulk
  Scenario: Listing 200 locations stays within budget
    Given a coordinator
    And 200 active locations
    When the coordinator lists the locations
    Then the answer has 200 LocationSummaries sorted by name
    And the call stays within 1 SOQL query, 0 DML statements, 1000 ms of CPU, and 2000 rows

  # ---------------------------------------------------------------------------------------------
  # SHF-010 Start a new program: pick where it happens (Console wizard step)
  # ---------------------------------------------------------------------------------------------

  @card:SHF-010 @api @ui @op:ShiftGeneration.listLocations @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram
  Scenario: A coordinator picks where a new program happens
    Given a coordinator has the Console open on New Program
      """
      {{org}}/lightning/n/PW_Console#/programs/new
      """
    And active locations "Main Warehouse" and "Eastside Pantry" and an inactive location "Old Warehouse"
    When the coordinator names the program "Food Rescue", picks "Main Warehouse" on the Where step, adds the role "Sorter", and presses only the blue button through to Publish
    Then the Where step offered "Eastside Pantry" and "Main Warehouse" by name, and not "Old Warehouse"
    And the review step read back "Main Warehouse" before Publish
    And the Role "Sorter" has Location "Main Warehouse"

  @card:SHF-010 @ui @op:ShiftGeneration.listLocations @negative
  Scenario: A program can be made before any location exists
    Given a coordinator has the Console open on New Program
    And the org has no active location
    When the coordinator reaches the Where step
    Then the step says in plain words that there are no places yet and that one can be added later
    And the blue button still goes on to the next step

  @card:SHF-010 @ui @op:ShiftGeneration.listLocations @bulk
  Scenario: A list of 200 locations stays usable on the Where step
    Given a coordinator has the Console open on New Program
    And the org has 200 active locations
    When the coordinator reaches the Where step
    Then the locations are sorted by name and can be searched by typing
    And the coordinator can reach every location with the keyboard alone

  # ---------------------------------------------------------------------------------------------
  # SHF-011 Close a location for a day (Console calendar)
  # ---------------------------------------------------------------------------------------------

  @card:SHF-011 @api @ui @op:ShiftGeneration.listLocations @op:ShiftGeneration.cancelLocationDay
  Scenario: Closing a location for a day cancels its shifts
    Given at "Main Warehouse" this Saturday: two shifts with 3 Confirmed Assignments between them
    And a coordinator has the Console open on the Calendar on this week
    When the coordinator clicks Close for a day, picks "Main Warehouse" and this Saturday, types "Ice storm", and confirms
    Then the screen says 2 shifts were cancelled and 3 people were told
    And both shifts show as Cancelled on the Calendar
    And a "Location closed" email (PW_Location_Closed) is queued for each of the 3 people

  @card:SHF-011 @api @ui @op:ShiftGeneration.cancelLocationDay @negative
  Scenario: Closing a day with no reason is caught in the box
    Given a coordinator has the Console open on the Calendar on this week
    When the coordinator clicks Close for a day, picks "Main Warehouse" and this Saturday, leaves the reason empty, and confirms
    Then the box shows the message for "PW_Error_Validation" next to the reason
    And no shift is cancelled

  @card:SHF-011 @api @ui @op:ShiftGeneration.cancelLocationDay @negative
  Scenario: Closing a location someone deleted says so
    Given a coordinator has the Close for a day box open with "Old Warehouse" picked
    And another coordinator deletes "Old Warehouse"
    When the coordinator confirms
    Then the box shows the message for "PW_Error_Not_Found"

  @card:SHF-011 @ui @a11y
  Scenario: Close for a day works with the keyboard alone
    Given a coordinator has the Console open on the Calendar
    When the coordinator closes a location for a day using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And every button has words and an icon
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # SHF-012 Share new programs at once
  # ---------------------------------------------------------------------------------------------

  @card:SHF-012 @api @op:ShiftGeneration.saveProgramDraft
  Scenario: Another coordinator can edit a program as soon as it is saved
    Given Chapters is off, and coordinators "Kim Diaz" and "Lee Park" with the "Portwood Coordinator" permission set group
    And an active Requirement "General waiver" made by an admin
    When "Kim Diaz" saves a new Program "Book Drive" with a Role "Sorter" that needs "General waiver"
    And the queued sharing job runs
    Then "Lee Park" can change "Book Drive", add a Shift to "Sorter", and link "General waiver" to "Sorter"

  @card:SHF-013 @api @op:ShiftGeneration.listPrograms
  Scenario: Each program role says whether it is for shifts or ongoing
    Given a Program "Tutoring" with a Role "Weekly Tutor" of Kind "Ongoing" and a Role "Book Fair Helper" of Kind "Shift"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls ShiftGeneration.listPrograms
    Then "Weekly Tutor" has kind "Ongoing" and "Book Fair Helper" has kind "Shift"
