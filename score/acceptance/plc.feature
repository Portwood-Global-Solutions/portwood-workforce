# Acceptance scenarios for the Placements module (PLC).
# Contract: score/contracts/placements.yaml. Cards: score/tasks/plc.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:plc
Feature: Ongoing placements
  Some roles are a commitment, not a shift: mentoring, tutoring, driving every week, or serving on
  a board. A Placement records who serves, in which role, on what schedule, under which
  supervisor, and for how long. The volunteer logs hours against it in the portal, and the
  supervisor approves them.

  # ---------------------------------------------------------------------------
  # PLC-001: Placements service (PW_PlacementsCoreService)
  # ---------------------------------------------------------------------------

  @card:PLC-001 @api @op:Placements.savePlacement
  Scenario: Save a placement
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    When "Casey Coordinator" calls Placements.savePlacement with:
      """json
      {
        "draft": {
          "contactId": "{Contact Ava Reed}",
          "roleId": "{Role Mentor}",
          "supervisorUserId": "{User Morgan Supervisor}",
          "scheduleText": "Tuesdays 4 to 6 pm",
          "startDate": "{today}",
          "endDate": "{6 months from today}",
          "hoursPerWeek": 2
        }
      }
      """
    Then the call succeeds and returns a PlacementView with status "Proposed", roleName "Mentor", and supervisorName "Morgan Supervisor"
    And one Placement (PW_Placement__c) is saved with:
      | field                                  | value               |
      | Person (PW_Contact__c)                 | Ava Reed            |
      | Role (PW_Role__c)                      | Mentor              |
      | Staff Supervisor (PW_Supervisor_User__c) | Morgan Supervisor |
      | Schedule (PW_Schedule__c)              | Tuesdays 4 to 6 pm  |
      | Start Date (PW_Start_Date__c)          | today               |
      | End Date (PW_End_Date__c)              | 6 months from today |
      | Hours per Week (PW_Hours_Per_Week__c)  | 2                   |

  @card:PLC-001 @api @op:Placements.savePlacement
  Scenario: Save placement updates an existing placement when its Id is given
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Schedule "Tuesdays 4 to 6 pm"
    When "Casey Coordinator" calls Placements.savePlacement with placementId of "P-1" and scheduleText "Thursdays 3 to 5 pm"
    Then the call succeeds
    And "Ava Reed" still has exactly one Placement in Role "Mentor", with Schedule "Thursdays 3 to 5 pm"

  @card:PLC-001 @api @op:Placements.savePlacement @negative
  Scenario: Save placement is refused when an answer is missing or wrong
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And these cases, each tried on its own:
      | problem                                   |
      | startDate is missing                      |
      | endDate is before startDate               |
      | scheduleText is blank                     |
      | scheduleText is 256 characters long       |
      | hoursPerWeek is -4                        |
    When "Casey Coordinator" calls Placements.savePlacement with a draft for "Ava Reed" in Role "Mentor" where the case's problem
    Then the call is refused with "PW_Error_Validation"
    And no Placement is saved

  @card:PLC-001 @api @op:Placements.savePlacement @negative
  Scenario: Save placement is refused: This person already has this commitment on those dates
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" from 1 month ago to 5 months from today
    When "Casey Coordinator" calls Placements.savePlacement with a new draft for "Ava Reed" in Role "Mentor" from today to 6 months from today
    Then the call is refused with "PW_Error_Plc_Overlap"
    And "Ava Reed" still has exactly one Placement in Role "Mentor"

  @card:PLC-001 @api @op:Placements.savePlacement @negative @security
  Scenario: Save placement runs in user mode
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Placements.savePlacement with a complete draft for "Ava Reed" in Role "Mentor"
    Then the call is refused
    And no Placement is saved

  @card:PLC-001 @api @op:Placements.listPlacements
  Scenario: Placements for staff
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And these Placements in Role "Mentor":
      | Person   | Status    | Staff Supervisor  |
      | Ava Reed | Active    | Morgan Supervisor |
      | Ben Ortiz | Active   | Casey Coordinator |
      | Cy Lane  | Ended     | Morgan Supervisor |
    And "Ava Reed" has Time Entries of 3 and 2 hours against her Placement this term
    When "Casey Coordinator" calls Placements.listPlacements with:
      """json
      { "filter": { "statuses": ["Active"], "roleIds": [], "supervisorUserId": "{User Morgan Supervisor}" } }
      """
    Then the call succeeds and returns 1 PlacementView
    And that PlacementView has contactName "Ava Reed" and hoursThisTerm 5

  @card:PLC-001 @api @op:Placements.listPlacements @negative
  Scenario: List placements is refused for a filter with a bad status
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    When "Casey Coordinator" calls Placements.listPlacements with statuses ["Someday"]
    Then the call is refused with "PW_Error_Validation"

  @card:PLC-001 @api @op:Placements.listPlacements @bulk
  Scenario: List 200 placements in one call
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And 200 Placements with Status "Active" in Role "Mentor", each with 2 Time Entries
    When "Casey Coordinator" calls Placements.listPlacements with statuses ["Active"]
    Then the call returns 200 PlacementViews
    And the call uses at most 3 SOQL queries, 0 DML statements, and 1000 ms of CPU

  @card:PLC-001 @api @op:Placements.endPlacement
  Scenario: End a placement on a date
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active" and no End Date
    When "Casey Coordinator" calls Placements.endPlacement with:
      """json
      { "placementId": "{Placement P-1}", "endDate": "{today}", "reason": "Moved Away" }
      """
    Then the call succeeds and returns a PlacementView with status "Ended", endReason "Moved Away", and endDate today
    And Placement "P-1" has Status "Ended", End Reason (PW_End_Reason__c) "Moved Away", and End Date today

  @card:PLC-001 @api @op:Placements.endPlacement @negative
  Scenario: End placement is refused for an Id that is not a placement
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    When "Casey Coordinator" calls Placements.endPlacement with the Id of a deleted Placement and endDate today
    Then the call is refused with "PW_Error_Not_Found"

  @card:PLC-001 @api @op:Placements.endPlacement @negative
  Scenario: End placement is refused when the end date is before the start date
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" with Start Date 1 month ago
    When "Casey Coordinator" calls Placements.endPlacement for "P-1" with endDate 2 months ago
    Then the call is refused with "PW_Error_Validation"
    And Placement "P-1" keeps its Status and End Date

  @card:PLC-001 @api @op:Placements.listMyCommitments @guest
  Scenario: The signed-in volunteer's placements (My Commitments)
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" and Schedule "Tuesdays 4 to 6 pm"
    And a volunteer "Ben Ortiz" with an Active Placement in Role "Mentor"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/placements/listMyCommitments
    Then the answer is HTTP 200 with 1 PlacementView
    And that PlacementView has roleName "Mentor" and scheduleText "Tuesdays 4 to 6 pm"
    And no PlacementView belongs to "Ben Ortiz"

  @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest
  Scenario: The signed-in volunteer logs hours against their own placement, for the supervisor to approve
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active" and Staff Supervisor "Morgan Supervisor"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with:
      """json
      { "entry": { "placementId": "{Placement P-1}", "entryDate": "{yesterday}", "hours": 3, "description": "Homework help" } }
      """
    Then the answer is HTTP 200 with a TimeEntryView whose hours is 3 and status is "Pending"
    And one Time Entry (PW_Time_Entry__c) is saved with:
      | field                          | value         |
      | Person (PW_Contact__c)         | Ava Reed      |
      | Placement (PW_Placement__c)    | P-1           |
      | Date (PW_Date__c)              | yesterday     |
      | Hours (PW_Hours__c)            | 3             |
      | What Was Done (PW_Description__c) | Homework help |
      | Status (PW_Status__c)          | Pending       |

  @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative
  Scenario: Log my placement hours is refused: This commitment has ended. Ask your coordinator to renew it
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 2 hours on yesterday for "P-1"
    Then the answer is HTTP 400 with label key "PW_Error_Plc_Ended"
    And no Time Entry is saved

  @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative
  Scenario: Log my placement hours is refused when the hours do not fit in one day
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 25 hours on yesterday for "P-1"
    Then the answer is HTTP 400 with label key "PW_Error_Hrs_Hours_Too_High"
    And no Time Entry is saved

  @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative @security
  Scenario: A volunteer cannot log hours against someone else's placement
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a volunteer "Ben Ortiz" with an Active Placement "P-2" in Role "Mentor"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 2 hours on yesterday for "P-2"
    Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    And no Time Entry is saved

  @card:PLC-001 @api @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest @negative @security
  Scenario: Placements core refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And these cases, each tried on its own:
      | operation           | session                                                                   |
      | listMyCommitments   | no session                                                                |
      | listMyCommitments   | a blank session                                                           |
      | listMyCommitments   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | listMyCommitments   | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | listMyCommitments   | a forged session key that matches no Portal Session                       |
      | logMyPlacementHours | no session                                                                |
      | logMyPlacementHours | a blank session                                                           |
      | logMyPlacementHours | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | logMyPlacementHours | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | logMyPlacementHours | a forged session key that matches no Portal Session                       |
      | logMyPlacementHours | a portal session with Sign-In Type "Kiosk" (no self scope)                |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/placements/the case's operation with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Placements service
    And no Time Entry is saved

  @card:PLC-001 @api @op:Placements.remindEndingPlacements @system
  Scenario: Weekly, tell coordinators about placements ending in the next 30 days
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement for "Ava Reed" in Role "Mentor" with Status "Active", Staff Supervisor "Morgan Supervisor", and End Date 20 days from today
    And a Placement for "Ben Ortiz" in Role "Mentor" with Status "Active" and End Date 45 days from today
    And a Placement for "Cy Lane" in Role "Mentor" with Status "Ended" and End Date 10 days from today
    When the system calls Placements.remindEndingPlacements with asOf today
    Then the call returns 1
    And a Message with template PW_Placement_Ending is logged for staff recipient "Morgan Supervisor" with Related Record ID set to "Ava Reed"'s Placement
    And no Message is logged for the Placements of "Ben Ortiz" or "Cy Lane"

  @card:PLC-001 @api @op:Placements.remindEndingPlacements @system @bulk
  Scenario: The placement reminder job handles 200 placements in one batch
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And 200 Placements with Status "Active" and End Dates in the next 30 days
    When PW_PlacementReminderJob runs one batch of 200
    Then the batch uses at most 2 SOQL queries, 1 DML statement, and 2000 ms of CPU
    And the batch returns 200

  # ---------------------------------------------------------------------------
  # PLC-002: Place someone in an ongoing role (Console screen "placements")
  # ---------------------------------------------------------------------------

  @card:PLC-002 @api @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement
  Scenario: A coordinator places a mentor for six months
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/placements", starts a new placement, picks "Ava Reed", Role "Mentor", supervisor "Morgan Supervisor", schedule "Tuesdays 4 to 6 pm", a start of today and an end 6 months from today, and clicks the blue button on the review step
    Then the placements list shows "Ava Reed" in "Mentor" ending 6 months from today
    And one Placement is saved for "Ava Reed" in Role "Mentor" with End Date 6 months from today

  @card:PLC-002 @api @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @negative
  Scenario: Ending a placement asks for a reason
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens "P-1" at "#/placements", clicks End placement, and tries to go on without a reason
    Then the step shows that a reason is needed and the blue button does not end the placement
    And Placement "P-1" still has Status "Active"

  @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement
  Scenario: Placements ending soon are flagged
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" and End Date 20 days from today
    And a Placement for "Ben Ortiz" in Role "Mentor" with Status "Active" and End Date 90 days from today
    When "Casey Coordinator" opens the Console at "#/placements"
    Then the row for "Ava Reed" is flagged as ending soon, in words and with an icon
    And the row for "Ben Ortiz" is not flagged

  @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.savePlacement @negative
  Scenario: The placements screen shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And "Casey Coordinator" is signed in to the Console
    And these cases, each tried on its own:
      | operation      | labelKey             | action                                  | message                                                       |
      | savePlacement  | PW_Error_Validation  | finishes the new placement wizard       | Something needs a fix. Check the answers marked in red.       |
      | savePlacement  | PW_Error_Plc_Overlap | finishes the new placement wizard       | This person already has this commitment on those dates.   |
      | endPlacement   | PW_Error_Not_Found   | ends a placement with a reason          | We couldn't find that. It may have been removed.              |
    And Placements.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" the case's action on "#/placements"
    Then the step shows the case's message

  @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @bulk @a11y
  Scenario: The placements list stays usable with 200 placements
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And listPlacements returns 200 PlacementViews
    When "Casey Coordinator" opens the Console at "#/placements"
    Then the list is paged, sortable by end date, and every row is reachable by keyboard

  @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @a11y
  Scenario: The placements screen works by keyboard only
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    When "Casey Coordinator" opens the Console at "#/placements" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # PLC-003: Log hours for your ongoing role (portal page "my-commitments")
  # ---------------------------------------------------------------------------

  @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
  Scenario: A mentor logs three hours
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-commitments", picks "Mentor", enters 3 hours for yesterday with "Homework help", and clicks the blue button
    Then the page thanks "Ava Reed" and shows the 3 hours as waiting for approval
    And one Time Entry is saved for "Ava Reed" against Placement "P-1" with Hours 3 and Status "Pending"

  @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
  Scenario: An ended placement cannot take new hours
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-commitments"
    Then "Mentor" shows as ended with no way to log hours
    And no Time Entry is saved

  @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
  Scenario: Hours show under My hours as pending
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Ava Reed" logged 3 hours for yesterday against "P-1" on "#/my-commitments"
    When "Ava Reed" opens My hours in the portal
    Then a line for 3 hours on yesterday shows with status "Pending"

  @card:PLC-003 @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
  Scenario: The commitments page sends a signed-out person to Sign in
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/my-commitments"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:PLC-003 @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest @security
  Scenario: A 401 answer on the commitments page clears the session
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" opens the portal at "#/my-commitments"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:PLC-003 @ui @op:Placements.logMyPlacementHours @guest @negative @security
  Scenario: The commitments page shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And "Ava Reed" is signed in to the portal by magic link
    And these cases, each tried on its own:
      | labelKey                    | message                                                            |
      | PW_Error_Not_Authorized     | You can't do that. Sign in again, or ask a coordinator for access. |
      | PW_Error_Plc_Ended          | This commitment has ended. Ask your coordinator to renew it.       |
      | PW_Error_Hrs_Hours_Too_High | That is more hours than fit in one day.                            |
    And Placements.logMyPlacementHours is set to fail with the case's labelKey
    When "Ava Reed" logs hours on "#/my-commitments"
    Then the step shows the case's message

  @card:PLC-003 @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest @a11y
  Scenario: The commitments page works on a small screen and by keyboard
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens "#/my-commitments" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:PLC-003 @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest @bulk @a11y
  Scenario: The commitments list stays usable with 200 placements
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And listMyCommitments returns 200 PlacementViews
    When "Ava Reed" opens the portal at "#/my-commitments"
    Then the list is paged, sorted, and every row is reachable by keyboard

  # ---------------------------------------------------------------------------
  # PLC-004: End a placement from its record (LWC pwEndPlacement)
  # ---------------------------------------------------------------------------

  @card:PLC-004 @api @ui @op:Placements.endPlacement
  Scenario: A placement ends with a reason
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" opens Placement "P-1" from the Placements list view, clicks the End Placement action, picks today, picks the reason "Moved Away", and clicks the blue button
    Then the action closes and the record shows Status "Ended" and End Date today
    And Placement "P-1" has End Reason "Moved Away"

  @card:PLC-004 @api @ui @op:Placements.endPlacement
  Scenario: An ended placement cannot end again
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" opens the End Placement action on Placement "P-1"
    Then the action says the placement has already ended and offers no blue button
    And Placement "P-1" keeps End Date 10 days ago

  @card:PLC-004 @api @ui @op:Placements.endPlacement
  Scenario: The person is thanked
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" ends Placement "P-1" with the End Placement action and the reason "Term Complete"
    Then a thank-you Message with template PW_Placement_Thank_You is logged for "Ava Reed" with Related Record ID set to Placement "P-1"
    And Placement "P-1" has Status "Completed" and Thanked On (PW_Thanked_On__c) set
    And ending it again sends no second thank-you

  @card:PLC-004 @ui @op:Placements.endPlacement @negative
  Scenario: The end placement action shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    And these cases, each tried on its own:
      | labelKey            | message                                                 |
      | PW_Error_Not_Found  | We couldn't find that. It may have been removed.        |
      | PW_Error_Validation | Something needs a fix. Check the answers marked in red. |
    And Placements.endPlacement is set to fail with the case's labelKey
    When "Casey Coordinator" ends Placement "P-1" with the End Placement action
    Then the action shows the case's message

  @card:PLC-004 @ui @op:Placements.endPlacement @a11y
  Scenario: The end placement action links to the Console and passes accessibility checks
    Given the default Portwood Settings
    And a Program "Youth Mentoring" with Status "Active"
    And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with Volunteer Status "Active"
    When "Casey Coordinator" opens the End Placement action on Placement "P-1"
    Then the "Open in Console" link points at "#/placements" for Placement "P-1"
    And the action is usable by keyboard only and the sa11y check finds no violations

  @card:PLC-006 @api @security
  Scenario: A supervisor reads their own Placement and cannot change it
    Given shift leads hold Read on Placement and PW_Supervised_Placements_Only, and the restriction rule PW_Placement_Supervised_Only is active
    And "Leo Lead" holds Portwood Shift Lead and is a member of PW_All_Staff
    And Placement "P1" for "Ava Reed" has "Leo Lead" as Staff Supervisor
    When Leo opens P1 from the weekly ending-placements email
    Then P1 opens for him
    And when Leo saves a new Schedule on P1, the save is refused for lack of access

  @card:PLC-006 @api @security
  Scenario: A shift lead cannot read a Placement another lead supervises
    Given shift leads hold Read on Placement and PW_Supervised_Placements_Only, and the restriction rule PW_Placement_Supervised_Only is active
    And "Leo Lead" and "Lee Lead" hold Portwood Shift Lead, are members of PW_All_Staff, and are on the North chapter's staff
    And Placement "P2" in the North chapter has "Lee Lead" as Staff Supervisor and is shared Read/Edit with PW_All_Staff and with the North chapter's group
    When Leo queries Placements in user mode, and opens P2 by its Id
    Then Leo finds only the Placements he supervises, and P2 tells him he does not have access

  @card:PLC-006 @api @security
  Scenario: A new Staff Supervisor takes the Placement over
    Given "Leo Lead" supervises Placement "P1"
    When "Casey Coordinator" changes P1's Staff Supervisor to "Lee Lead"
    Then Lee can open P1, and Leo no longer can
    And P1 has one share with reason Supervisor, to Lee

  @card:PLC-006 @api @bulk
  Scenario: 200 Placements change supervisor in one save
    Given 200 Placements with "Leo Lead" as Staff Supervisor
    When an admin sets Staff Supervisor to "Lee Lead" on all 200 in one save
    Then each has one Supervisor share, to Lee, and Leo finds none of them
    And the save used one query and two DML statements for the shares

  # PLC-007: rebuild Placement supervisor shares (PW_PlacementSharingRecalcJob, A54)
  @card:PLC-007 @api @security
  Scenario: Rebuilding shares gives an older Placement its Supervisor share
    Given Placement "P3" has "Leo Lead" as Staff Supervisor and no Supervisor share, as a Placement saved before PW_PlacementTrigger existed
    And Placement "P4" has a Supervisor share to "Lee Lead", who no longer supervises it
    When an admin runs PW_PlacementSharingRecalcJob, as Recalculate in Placement's Apex Sharing Recalculations does
    Then P3 has one Supervisor share, to Leo, and Leo can open P3
    And P4's share to Lee is gone, and its All Staff and Chapter Member shares are unchanged

  @card:PLC-007 @api @negative @security
  Scenario: Rebuilding shares gives none to the owner, a blank supervisor, or an inactive user
    Given Placements whose Staff Supervisor is their owner, is blank, or is an inactive user
    When an admin runs PW_PlacementSharingRecalcJob
    Then none of them has a Supervisor share
    And a share that fails to save is logged to PW_ErrorLog, and the run goes on

  @card:PLC-007 @api
  Scenario: Rebuilding shares for 400 Placements runs in batches of 200
    Given 400 Placements with a Staff Supervisor and no Supervisor share
    When an admin runs PW_PlacementSharingRecalcJob
    Then each Placement has one Supervisor share, to its supervisor
    And each batch of 200 used two queries and at most two DML statements for the shares
