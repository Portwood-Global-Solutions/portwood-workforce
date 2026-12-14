@module:scr
Feature: Screening
  Gets new volunteers ready to serve: screening plans with ordered steps for a program or role, a
  board of people by step, references answered on a public single-use form, interviews booked by
  email, and a clear yes or no on whether each person is cleared for each role.

  # ---------------------------------------------------------------------------------------------
  # SCR-001 Screening service: pipeline
  # ---------------------------------------------------------------------------------------------

  @card:SCR-001 @api @op:Screening.savePlan
  Scenario: Save a screening plan and its ordered steps
    Given a coordinator
    And a program "Youth Mentoring" with a role "Mentor"
    When the coordinator saves a plan "Mentor Screening" for the role "Mentor" with three steps
      """
      { "draft": { "name": "Mentor Screening", "roleId": "{Mentor}", "steps": [
          { "name": "Interview", "stepType": "Interview", "sortOrder": 1, "required": true },
          { "name": "Two references", "stepType": "Reference", "sortOrder": 2, "required": true },
          { "name": "Background check", "stepType": "Background Check", "sortOrder": 3, "required": true } ] } }
      """
    Then a Screening Plan "Mentor Screening" exists for the role "Mentor", Active
    And it has 3 Screening Steps: "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3), each Required
      """
      Screening Plan = PW_Screening_Plan__c (Name, PW_Role__c, PW_Active__c)
      Screening Step = PW_Screening_Step__c (PW_Screening_Plan__c, Name, PW_Step_Type__c, PW_Order__c, PW_Required__c)
      """
    And the answer is the saved plan with a planId and a stepId for each step

  @card:SCR-001 @api @op:Screening.savePlan
  Scenario: Saving a plan again changes its steps in place
    Given a coordinator
    And a plan "Mentor Screening" with steps "Interview" (Order 1) and "Background check" (Order 2)
    When the coordinator saves the plan with "Background check" moved to Order 1, "Interview" to Order 2, and a new step "Orientation" at Order 3
    Then the plan has 3 Screening Steps in the order "Background check", "Interview", "Orientation"
    And "Background check" and "Interview" keep their Ids

  @card:SCR-001 @api @op:Screening.savePlan @negative
  Scenario: Save plan is refused: Add at least one step to the plan
    Given a coordinator
    And a role "Mentor"
    When the coordinator saves a plan "Mentor Screening" for "Mentor" with no steps
      """
      { "draft": { "name": "Mentor Screening", "roleId": "{Mentor}", "steps": [] } }
      """
    Then the call is refused with "PW_Error_Scr_Plan_Has_No_Steps"
    And no Screening Plan is saved

  @card:SCR-001 @api @op:Screening.savePlan @negative
  Scenario: Save plan is refused when the plan has no name
    Given a coordinator
    When the coordinator saves a plan with a blank name and one Interview step
      """
      { "draft": { "name": "", "steps": [ { "name": "Interview", "stepType": "Interview", "sortOrder": 1, "required": true } ] } }
      """
    Then the call is refused with "PW_Error_Validation"
    And no Screening Plan is saved

  @card:SCR-001 @api @op:Screening.savePlan @negative @security
  Scenario: Save plan changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Safety_Officer, PW_Chapter_Coordinator
      """
    When that user saves a plan "Mentor Screening" with one Interview step
    Then the call is refused
    And no Screening Plan or Screening Step is saved

  @card:SCR-001 @api @op:Screening.getBoard
  Scenario: The Screening Board for one plan, volunteers grouped by step
    Given a coordinator
    And a plan "Mentor Screening" with steps "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3)
    And volunteers "Ana Ruiz" and "Ben Cole" on the plan who have not finished "Interview"
    And a volunteer "Cara Diaz" on the plan who passed "Interview" 4 days ago and has not finished "Two references"
    When the coordinator opens the board for "Mentor Screening"
    Then the answer has 3 columns in step order: "Interview", "Two references", "Background check"
    And the "Interview" column has cards for Ana and Ben
    And the "Two references" column has a card for Cara with daysInStep 4
    And the "Background check" column has no cards

  @card:SCR-001 @api @op:Screening.getBoard @negative
  Scenario: The board for a plan that was deleted is refused
    Given a coordinator
    And a plan "Old Plan" that was deleted
    When the coordinator opens the board for "Old Plan"
    Then the call is refused with "PW_Error_Not_Found"

  @card:SCR-001 @api @op:Screening.enrollVolunteers
  Scenario: Put volunteers on a plan (by hand, or on application approval)
    Given a coordinator
    And a plan "Mentor Screening" with steps "Interview" and "Two references"
    And volunteers "Ana Ruiz" and "Ben Cole"
    When the coordinator puts Ana and Ben on "Mentor Screening"
    Then Ana and Ben each have a Screening Progress record for "Interview" and for "Two references", each with Status "Not Started"
      """
      Screening Progress = PW_Volunteer_Screening__c (PW_Contact__c, PW_Screening_Step__c, PW_Status__c)
      """
    And the answer has 2 RecordResults with success true
    And Ana and Ben appear in the "Interview" column of the board

  @card:SCR-001 @api @op:Screening.enrollVolunteers @system
  Scenario: Approving an application puts the applicant on the role's plan
    Given a plan "Mentor Screening" for the role "Mentor" with steps "Interview" and "Two references"
    And a volunteer "Ana Ruiz" with an Application for "Mentor" that was just approved
    When the system puts Ana on "Mentor Screening" for her approved application
    Then Ana has a Screening Progress record for each step of "Mentor Screening", each linked to her Application
      """
      PW_Volunteer_Screening__c.PW_Application__c = Ana's PW_Application__c
      """

  @card:SCR-001 @api @op:Screening.enrollVolunteers @system
  Scenario: A plan with a background check step leaves the check to a safety officer
    Given a plan "Mentor Screening" with steps "Interview" and "Background check" (Type "Background Check")
    And the background check slot is ready
    And a volunteer "Ana Ruiz"
    When the system puts Ana on "Mentor Screening"
    Then Ana has a Screening Progress record for "Background check" with Status "Not Started"
    And no Background Check is made for Ana and ProviderSlots.requestBackgroundChecks is not called
    And a Safety Officer starts the check from the Background Checks screen"

  @card:SCR-001 @api @op:Screening.listPlans
  Scenario: Screening plans with their program or role
    Given a coordinator
    And a plan "Mentor Screening" for the role "Mentor" with 3 steps and 2 people in progress
    And a plan "Pantry Screening" for the program "Food Rescue" with 1 step and nobody in progress
    And an inactive plan "Old Plan"
    When the coordinator lists the plans
    Then the answer has 3 ScreeningPlanViews: "Mentor Screening" with roleName "Mentor", stepCount 3, inProgress 2, and "Pantry Screening" with programName "Food Rescue", stepCount 1, inProgress 0, both active
    And "Old Plan" comes last with active false
    And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU

  @card:SCR-001 @api @op:Screening.decideSteps @negative @security
  Scenario: A background check step is decided only by a safety officer
    Given a coordinator
    And a volunteer "Ana Ruiz" on "Mentor Screening" with "Background check" (Type "Background Check") Not Started
    When the coordinator passes Ana's "Background check"
    Then the call is refused with "PW_Error_Scr_Check_Step_Locked"
    And Ana's "Background check" is still Not Started
    And the same decision by a Safety Officer passes the step, because they may edit PW_Background_Check__c

  @card:SCR-001 @api @op:Screening.enrollVolunteers @negative
  Scenario: Enroll volunteers is refused: This person is already on this plan
    Given a coordinator
    And a plan "Mentor Screening"
    And a volunteer "Ana Ruiz" who is already on "Mentor Screening"
    And a volunteer "Ben Cole" who is not on it
    When the coordinator puts Ana and Ben on "Mentor Screening" in one call
    Then Ana's row answers "PW_Error_Scr_Already_Enrolled" and Ben's row succeeds
    And Ana still has exactly one Screening Progress record per step of the plan, and Ben has one per step

  @card:SCR-001 @api @op:Screening.enrollVolunteers @negative
  Scenario: Enroll volunteers is refused for more than 200 people
    Given a coordinator
    And a plan "Mentor Screening"
    And 201 volunteers
    When the coordinator puts all 201 volunteers on "Mentor Screening" in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Screening Progress record is created

  @card:SCR-001 @api @op:Screening.enrollVolunteers @bulk
  Scenario: Put 200 volunteers on a plan in one call
    Given a coordinator
    And a plan "Mentor Screening" with steps "Interview" and "Two references"
    And 200 volunteers
    When the coordinator puts all 200 volunteers on "Mentor Screening"
    Then 400 Screening Progress records exist, two for each volunteer, each with Status "Not Started"
    And the answer has 200 RecordResults with success true
    And the call stays within 3 SOQL queries, 1 DML statement, and 1500 ms of CPU

  @card:SCR-001 @api @op:Screening.decideSteps
  Scenario: Pass, fail, or waive volunteers on a step
    Given a coordinator
    And a plan "Mentor Screening" with steps "Interview" and "Two references"
    And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" on the plan, each with "Interview" In Progress
    When the coordinator passes Ana, fails Ben with the note "Not a fit for one-on-one work", and waives Cara on "Interview" in one decision each
      """
      Three StepDecisions: { "volunteerScreeningIds": [Ana's Interview], "status": "Passed" },
      { "volunteerScreeningIds": [Ben's Interview], "status": "Failed", "note": "Not a fit for one-on-one work" },
      { "volunteerScreeningIds": [Cara's Interview], "status": "Waived" }; the harness sends them as three calls
      """
    Then Ana's "Interview" has Status "Passed", Completed On today, and Reviewer the coordinator
    And Ben's "Interview" has Status "Failed" and Staff Notes "Not a fit for one-on-one work"
    And Cara's "Interview" has Status "Waived"
      """
      PW_Volunteer_Screening__c (PW_Status__c, PW_Completed_On__c, PW_Reviewer__c, PW_Notes__c)
      """
    And each answer is the updated ScreeningCard

  @card:SCR-001 @api @op:Screening.decideSteps @negative
  Scenario: A step decision must be pass, fail, or waive
    Given a coordinator
    And a volunteer "Ana Ruiz" with "Interview" In Progress
    When the coordinator decides Ana's "Interview" with status "Not Started"
    Then the call is refused with "PW_Error_Validation"
    And Ana's "Interview" is still In Progress

  @card:SCR-001 @api @op:Screening.decideSteps @negative
  Scenario: A step decision is refused for more than 200 people
    Given a coordinator
    And 201 volunteers with "Interview" In Progress
    When the coordinator passes all 201 on "Interview" in one decision
    Then the call is refused with "PW_Error_Too_Many"
    And every "Interview" is still In Progress

  @card:SCR-001 @api @op:Screening.decideSteps @bulk
  Scenario: Pass 200 volunteers on a step in one decision
    Given a coordinator
    And 200 volunteers on "Mentor Screening" with "Orientation" In Progress
    When the coordinator passes all 200 on "Orientation" in one decision
    Then all 200 have "Orientation" with Status "Passed" and Completed On today
    And the answer has 200 ScreeningCards
    And the call stays within 6 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:SCR-001 @api @op:Screening.scheduleInterview
  Scenario: Book an interview and email the volunteer with a calendar file
    Given a coordinator
    And a volunteer "Ana Ruiz" with an email address on "Mentor Screening", her "Interview" Not Started
    When the coordinator books Ana's interview for next Tuesday at 10:00 for 30 minutes at "Main Office, Room 2"
      """
      { "request": { "volunteerScreeningId": "{Ana's Interview}", "startsAt": "<next Tuesday 10:00 in the org's time zone>", "durationMinutes": 30, "place": "Main Office, Room 2" } }
      """
    Then Ana's "Interview" has Status "In Progress"
    And her Screening Progress has Interview At next Tuesday 10:00, Interview Length (Minutes) 30, and Interview Place "Main Office, Room 2"
      """
      PW_Volunteer_Screening__c (PW_Interview_At__c, PW_Interview_Minutes__c, PW_Interview_Place__c)
      """
    And an "Interview booked" email (PW_Interview_Booked) is queued for Ana with a calendar file for next Tuesday 10:00 to 10:30 at "Main Office, Room 2" (TemplatedSend.calendarInvite, eventKey Ana's Screening Progress Id)
    And the answer is Ana's ScreeningCard with status "In Progress"

  @card:SCR-001 @api @op:Screening.scheduleInterview @negative
  Scenario: Booking an interview for a progress record that was deleted is refused
    Given a coordinator
    And a Screening Progress record that was deleted
    When the coordinator books an interview on it for next Tuesday at 10:00 for 30 minutes
    Then the call is refused with "PW_Error_Not_Found"
    And no email is queued

  @card:SCR-001 @api @op:Screening.scheduleInterview @negative
  Scenario: Booking an interview in the past is refused
    Given a coordinator
    And a volunteer "Ana Ruiz" with "Interview" Not Started
    When the coordinator books Ana's interview for yesterday at 10:00 for 30 minutes
    Then the call is refused with "PW_Error_Validation"
    And no email is queued

  @card:SCR-001 @api @op:Screening.getClearance @system
  Scenario: Whether each volunteer has passed every required step for each role (Eligibility calls this)
    Given a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check" and an optional step "Orientation"
    And a role "Sorter" with no screening plan
    And a volunteer "Ana Ruiz" who passed "Interview" and was waived on "Background check"
    And a volunteer "Ben Cole" who passed "Interview" and has "Background check" In Progress
    When the system asks for clearance for Ana and Ben for the roles "Mentor" and "Sorter"
    Then the answer has 4 ClearanceViews
    And Ana is cleared for "Mentor" with no missing steps
    And Ben is not cleared for "Mentor", with missingSteps ["Background check"]
    And Ana and Ben are both cleared for "Sorter"

  @card:SCR-001 @api @op:Screening.getClearance
  Scenario: A person not on a role's plan is not cleared for it
    Given a coordinator
    And a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check"
    And a volunteer "Dev Shah" who is not on any plan
    When the coordinator asks for clearance for Dev for "Mentor"
    Then Dev is not cleared for "Mentor", with missingSteps ["Interview", "Background check"]

  @card:SCR-001 @api @op:Screening.getClearance @system @negative
  Scenario: Clearance is refused for more than 50 roles at once
    Given a volunteer "Ana Ruiz"
    And 51 roles
    When the system asks for clearance for Ana for all 51 roles
    Then the call is refused with "PW_Error_Too_Many"

  @card:SCR-001 @api @op:Screening.getClearance @system @bulk
  Scenario: Clearance for 200 volunteers in one call
    Given a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check"
    And 200 volunteers on the plan, 100 who passed both steps and 100 who passed only "Interview"
    When the system asks for clearance for all 200 volunteers for "Mentor"
    Then the answer has 200 ClearanceViews: 100 cleared and 100 not cleared with missingSteps ["Background check"]
    And the call stays within 5 SOQL queries, 0 DML statements, and 1500 ms of CPU

  @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest
  Scenario: The signed-in volunteer's progress through screening
    Given a plan "Mentor Screening" with steps "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3)
    And a volunteer "Ana Ruiz" who passed "Interview" and has "Two references" and "Background check" Not Started
    And a volunteer "Ben Cole" on the same plan who failed "Interview"
    And Ana is signed in to the portal
    When Ana asks for her screening steps
      """
      POST /services/apexrest/portwood/v1/screening/listMyScreeningSteps  { "session": "<Ana's session key>" }
      """
    Then the answer has 3 MyScreeningSteps in step order: "Interview" Passed, "Two references" Not Started, "Background check" Not Started
    And "Two references" carries actionKey "shareReferences", "Background check" carries "waitForBackgroundCheck", and "Interview" has none
    And nothing of Ben's is in the answer
    And no answer carries staff notes, reviewer names, or background check results

  @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest @negative @security
  Scenario: Screening pipeline refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" on "Mentor Screening"
    When each of these sessions asks for screening steps:
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check

  @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest @negative @security
  Scenario: A volunteer cannot ask for someone else's screening steps
    Given volunteers "Ana Ruiz" and "Ben Cole", both on "Mentor Screening"
    And Ana is signed in to the portal
    When Ana asks for her screening steps with Ben's Contact Id added to the request body
      """
      { "session": "<Ana's session key>", "contactId": "{Ben Cole}" }
      """
    Then the call is refused with status 400, because the body has a field the operation does not take
    And nothing of Ben's is in the answer

  # ---------------------------------------------------------------------------------------------
  # SCR-002 Screening service: references
  # ---------------------------------------------------------------------------------------------

  @card:SCR-002 @api @op:Screening.requestReferences
  Scenario: Email referees a single-use link to the reference form
    Given a coordinator
    And a volunteer "Ana Ruiz" on "Mentor Screening", with her "Two references" step Not Started
    When the coordinator asks "Pat Lane" at pat.lane@example.org and "Sam Ortiz" at sam.ortiz@example.org for references for Ana
      """
      { "requests": [
          { "contactId": "{Ana Ruiz}", "refereeName": "Pat Lane", "refereeEmail": "pat.lane@example.org" },
          { "contactId": "{Ana Ruiz}", "refereeName": "Sam Ortiz", "refereeEmail": "sam.ortiz@example.org" } ] }
      """
    Then Ana has 2 References with Status "Requested", Requested On now, and Link Expires At in the future
      """
      Reference = PW_Reference__c (PW_Contact__c, PW_Volunteer_Screening__c, PW_Referee_Name__c, PW_Referee_Email__c,
        PW_Status__c = Requested, PW_Requested_On__c, PW_Form_Link_Digest__c, PW_Link_Expires_At__c)
      """
    And each Reference stores only the SHA-256 digest of its link key, never the key itself
    And a "Reference request" email (PW_Reference_Request) is queued to each referee, with a link to the reference form that carries the key after "#"
    And the answer has 2 RecordResults with success true

  @card:SCR-002 @api @op:Screening.requestReferences @negative
  Scenario: A reference request with a bad email address is refused
    Given a coordinator
    And a volunteer "Ana Ruiz"
    When the coordinator asks "Pat Lane" at "not-an-email" for a reference for Ana
    Then the call is refused with "PW_Error_Validation"
    And no Reference is created
    And no email is queued

  @card:SCR-002 @api @op:Screening.requestReferences @negative
  Scenario: Reference requests are refused for more than 200 referees
    Given a coordinator
    And a volunteer "Ana Ruiz"
    When the coordinator sends 201 reference requests in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Reference is created

  @card:SCR-002 @api @op:Screening.requestReferences @negative @security
  Scenario: Reference requests change nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
    And a volunteer "Ana Ruiz"
    When that user asks "Pat Lane" at pat.lane@example.org for a reference for Ana
    Then the call is refused
    And no Reference is created
    And no email is queued

  @card:SCR-002 @api @op:Screening.requestReferences @bulk
  Scenario: Send 200 reference requests in one call
    Given a coordinator
    And 100 volunteers on "Mentor Screening"
    When the coordinator sends 2 reference requests for each of the 100 volunteers, 200 in one call
    Then 200 References exist with Status "Requested", each with its own link digest
    And 200 "Reference request" emails (PW_Reference_Request) are queued
    And the call stays within 2 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:SCR-002 @api @op:Screening.getReferenceForm @public
  Scenario: Open the public reference form behind a single-use link
    Given Portwood Settings has Organization Name "Riverside Food Bank"
    And a volunteer "Ana Ruiz" with a Reference requested from "Pat Lane", its link unused and not expired
    And the reference questions are the active Intake Form with Purpose "Reference Check"
      """
      PW_Intake_Form__c (PW_Purpose__c = Reference Check, PW_Active__c = true) with 3 PW_Form_Question__c
      """
    When someone with no session opens the reference form with the link's key
      """
      POST /services/apexrest/portwood/v1/screening/getReferenceForm  { "referenceKey": "<the key from the email>" }
      """
    Then the answer is a ReferenceFormView with volunteerFirstName "Ana", organizationName "Riverside Food Bank", the 3 questions, and the expiry date
    And the answer carries no last name, email, phone, or record Id of Ana's
    And the Reference's link is not used up by opening the form

  @card:SCR-002 @api @op:Screening.getReferenceForm @public @negative
  Scenario: Get reference form is refused: This reference link was already used or has expired
    Given a Reference whose link was already used to send answers
    And a Reference whose Link Expires At was yesterday
    And a key that matches no Reference
    When someone with no session opens the reference form with each of the three keys
    Then every call is refused with "PW_Error_Scr_Link_Used" with status 400
    And the three answers are identical, so nobody can tell a used link from an expired or unknown one

  @card:SCR-002 @api @op:Screening.getReferenceForm @public @negative @security
  Scenario: Guessing reference links is rate limited
    Given the reference form's rate limit for one address is reached
      """
      PW_RateLimiter bucket for the caller's IP address is at its limit (PW_Rate_Limit_Bucket__c)
      """
    When someone at that address opens the reference form with any key
    Then the call is refused with "PW_Error_Rate_Limited" with status 429
    And no Reference is read

  @card:SCR-002 @api @op:Screening.submitReference @public
  Scenario: Store a referee's answers and use up the link
    Given a volunteer "Ana Ruiz" on "Mentor Screening" with her "Two references" step Not Started and References Needed 2
    And a Reference for Ana from "Pat Lane", its link unused and not expired
    And the reference questions "How do you know Ana?" (required) and "Would you recommend her?" (required, options Yes, With Reservations, No)
    When Pat sends the form with no session, answering "Coach for 3 years" and "Yes"
      """
      { "response": { "referenceKey": "<the key>", "refereeName": "Pat Lane",
          "answers": [ { "questionId": "{How do you know Ana?}", "value": "Coach for 3 years" },
                       { "questionId": "{Would you recommend her?}", "value": "Yes" } ] } }
      """
    Then the answer is a SubmitResult with accepted true and a thank-you messageKey
    And the Reference has Status "Received", Received On now, Would Recommend "Yes", and the answers in Response
      """
      PW_Reference__c (PW_Status__c = Received, PW_Received_On__c, PW_Recommends__c = Yes, PW_Response__c)
      """
    And the Reference's link is used up, so the same key opens nothing again
    And Ana's "Two references" step has Status "In Progress"

  @card:SCR-002 @api @op:Screening.submitReference @public @negative
  Scenario: A reference link works only once
    Given a Reference from "Pat Lane" whose answers were already sent
    When someone sends the form again with the same key
    Then the call is refused with "PW_Error_Scr_Link_Used" with status 400
    And the Reference's Response is unchanged

  @card:SCR-002 @api @op:Screening.submitReference @public @negative
  Scenario: A reference form with a required answer missing is refused
    Given a Reference from "Pat Lane", its link unused and not expired
    And the required question "How do you know Ana?"
    When Pat sends the form with that question left blank
    Then the call is refused with "PW_Error_Validation" with status 400
    And the Reference still has Status "Requested" and its link still works

  @card:SCR-002 @api @op:Screening.submitReference @public @negative @security
  Scenario: Sending reference answers is rate limited
    Given the reference form's rate limit for one address is reached
    When someone at that address sends reference answers with any key
    Then the call is refused with "PW_Error_Rate_Limited" with status 429
    And no Reference changes

  @card:SCR-002 @api @op:Screening.submitReference @public @negative @security
  Scenario: A reference link cannot write to another volunteer's reference
    Given a Reference for "Ana Ruiz" from "Pat Lane" and a Reference for "Ben Cole" from "Sam Ortiz", both unused
    When Pat sends answers with Ana's key and a question Id that belongs to Ben's reference form
    Then the call is refused with "PW_Error_Validation" with status 400
    And Ben's Reference is unchanged

  # ---------------------------------------------------------------------------------------------
  # SCR-003 Set up screening steps (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:SCR-003 @api @ui @op:Screening.savePlan
  Scenario: An admin saves a plan with an interview and two references
    Given an admin has the Console open on New Plan
      """
      {{org}}/lightning/n/PW_Console#/screening/plans/new
      """
    And a program "Youth Mentoring" with a role "Mentor"
    When the admin names the plan "Mentor Screening", adds an Interview step and a Reference step needing 2 references, picks the role "Mentor", and clicks Save on the review step
    Then the review step read back "Interview, then 2 references" before Save
    And a Screening Plan "Mentor Screening" exists for "Mentor" with an "Interview" step (Order 1) and a "Reference" step (Order 2) with References Needed 2
    And the screen says the plan is saved

  @card:SCR-003 @api @ui @op:Screening.savePlan @negative
  Scenario: A plan needs at least one step
    Given an admin has the Console open on New Plan
    When the admin names the plan "Empty Plan", adds no steps, and presses the blue button on the Steps step
    Then the Steps step shows the message for "PW_Error_Scr_Plan_Has_No_Steps"
    And the wizard stays on the Steps step
    And no Screening Plan is saved

  @card:SCR-003 @api @ui @op:Screening.savePlan @op:Screening.listPlans @op:Screening.getBoard
  Scenario: Roles using the plan show it
    Given an admin has the Console open on New Plan
    And a program "Youth Mentoring" with roles "Mentor" and "Tutor"
    When the admin saves the plan "Mentor Screening" with an Interview step for the role "Mentor"
    Then the role "Mentor" shows "Mentor Screening" as its screening plan
    And the role "Tutor" shows no screening plan
    And the board for "Mentor Screening" opens with an "Interview" column

  @card:SCR-003 @api @ui @op:Screening.savePlan
  Scenario: The plan wizard reaches Save with the blue button alone
    Given an admin has the Console open on New Plan
    When the admin gives only the required answers and presses only the blue button
    Then the wizard reaches the review step and Save calls Screening.savePlan once

  @card:SCR-003 @ui @op:Setup.saveWizardDraft
  Scenario: Stop keeps the plan wizard as a draft
    Given an admin has the Console open on New Plan
    And the admin has named the plan "Mentor Screening" and added an Interview step
    When the admin presses Stop
    Then a Wizard Draft for the plan wizard is saved at the Steps step
      """
      Setup.saveWizardDraft; PW_Wizard_Draft__c (PW_Wizard_Name__c, PW_Step__c = the Steps step's key, PW_State_Json__c)
      """
    And reopening New Plan from Home resumes at the Steps step with the Interview step filled in
    And Back is a plain link, not a button

  @card:SCR-003 @api @ui @op:Screening.savePlan @negative
  Scenario: A plan with no name says what to fix
    Given an admin has the Console open on New Plan
    When the admin leaves the name blank, adds an Interview step, and clicks Save on the review step
    Then the step shows the message for "PW_Error_Validation"
    And no Screening Plan is saved

  @card:SCR-003 @ui @op:Screening.getBoard @bulk
  Scenario: A plan with 200 people on its first step stays usable
    Given an admin has the Console open on Screening
    And a plan "Mentor Screening" with 200 volunteers on its "Interview" step
    When the admin opens the board for "Mentor Screening"
    Then the "Interview" column shows the people a page at a time, longest waiting first
    And the admin can reach every page and every card with the keyboard alone

  @card:SCR-003 @ui @a11y
  Scenario: The plan wizard works with the keyboard alone
    Given an admin has the Console open on New Plan
    When the admin builds and saves a plan using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on any step of the wizard

  # ---------------------------------------------------------------------------------------------
  # SCR-004 Move people through screening (Console board)
  # ---------------------------------------------------------------------------------------------

  @card:SCR-004 @api @ui @op:Screening.getBoard @op:Screening.decideSteps
  Scenario: A coordinator passes an interview and the person moves on
    Given a coordinator has the Console open on Screening
      """
      {{org}}/lightning/n/PW_Console#/screening
      """
    And a plan "Mentor Screening" with steps "Interview" and "Two references"
    And a volunteer "Ana Ruiz" in the "Interview" column
    When the coordinator clicks Ana, then Pass on the Interview step
    Then Ana's card moves to the "Two references" column
    And Ana's "Interview" has Status "Passed" and Reviewer the coordinator

  @card:SCR-004 @api @ui @op:Screening.requestReferences
  Scenario: Reference requests go out by email
    Given a coordinator has the Console open on Screening
    And a volunteer "Ana Ruiz" in the "Two references" column
    When the coordinator clicks Ana, clicks Ask for references, enters "Pat Lane" at pat.lane@example.org and "Sam Ortiz" at sam.ortiz@example.org, and sends
    Then the screen says 2 reference requests were sent
    And a "Reference request" email (PW_Reference_Request) is queued to Pat and to Sam
    And Ana has 2 References with Status "Requested"

  @card:SCR-004 @api @ui @op:Screening.decideSteps @op:Screening.getClearance
  Scenario: A person who passes every step is cleared
    Given a coordinator has the Console open on Screening
    And a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Two references"
    And a volunteer "Ana Ruiz" who passed "Interview" and is in the "Two references" column
    When the coordinator clicks Ana, then Pass on the "Two references" step
    Then Ana's card shows she is cleared for "Mentor"
    And clearance for Ana for "Mentor" answers cleared true with no missing steps
    And a "You are cleared" email (PW_Screening_Cleared) is queued for Ana

  @card:SCR-004 @api @ui @op:Screening.enrollVolunteers @negative
  Scenario: Adding someone already on the plan says so
    Given a coordinator has the Console open on Screening
    And a volunteer "Ana Ruiz" already on "Mentor Screening"
    When the coordinator clicks Add people, picks Ana, and confirms
    Then the step shows the message for "PW_Error_Scr_Already_Enrolled"
    And Ana still has exactly one Screening Progress record per step

  @card:SCR-004 @api @ui @op:Screening.scheduleInterview
  Scenario: A coordinator books an interview from the board
    Given a coordinator has the Console open on Screening
    And a volunteer "Ana Ruiz" in the "Interview" column
    When the coordinator clicks Ana, clicks Book interview, picks next Tuesday at 10:00 for 30 minutes at "Main Office", and confirms
    Then Ana's card shows the interview time
    And an "Interview booked" email (PW_Interview_Booked) is queued for Ana with a calendar file

  @card:SCR-004 @api @ui @op:Screening.requestReferences @negative
  Scenario: A reference request with a bad email says what to fix
    Given a coordinator has the Console open on Screening
    And a volunteer "Ana Ruiz" in the "Two references" column
    When the coordinator clicks Ask for references, enters "Pat Lane" at "not-an-email", and sends
    Then the step shows the message for "PW_Error_Validation"
    And no Reference is created

  @card:SCR-004 @api @ui @op:Screening.getBoard @negative
  Scenario: A board for a deleted plan says it is gone
    Given a coordinator has the Console open on the board of a plan that was then deleted
    When the coordinator reloads the board
    Then the screen shows the message for "PW_Error_Not_Found"

  @card:SCR-004 @api @ui @op:Screening.enrollVolunteers @negative
  Scenario: Adding more than 200 people at once says to pick fewer
    Given a coordinator has the Console open on Screening
    And 201 volunteers
    When the coordinator clicks Add people, picks all 201, and confirms
    Then the step shows the message for "PW_Error_Too_Many"
    And no Screening Progress record is created

  @card:SCR-004 @ui @op:Screening.getBoard @bulk
  Scenario: A board with 200 people stays usable
    Given a coordinator has the Console open on Screening
    And a plan "Mentor Screening" with 200 volunteers spread across its steps
    When the coordinator opens the board for "Mentor Screening"
    Then each column shows its people a page at a time
    And the coordinator can reach every column, page, and card with the keyboard alone

  @card:SCR-004 @ui @a11y
  Scenario: The Screening board works with the keyboard alone
    Given a coordinator has the Console open on Screening
    When the coordinator opens a person, passes a step, and asks for references using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on the board, the side panel, or the Ask for references box

  # ---------------------------------------------------------------------------------------------
  # SCR-005 Finish your screening steps (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
  Scenario: A volunteer sees two steps left
    Given a plan "Mentor Screening" with steps "Interview", "Two references", and "Background check"
    And a volunteer "Ana Ruiz" who passed "Interview" and has the other two Not Started
    And Ana is signed in to the portal
    When Ana clicks Screening
      """
      {{site}}/#/screening
      """
    Then she sees "2 steps left"
    And she sees "Two references" and "Background check", each with what to do next

  @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
  Scenario: A finished step shows as done
    Given a volunteer "Ana Ruiz" who passed "Interview" and was waived on "Orientation"
    And Ana is signed in to the portal
    When Ana clicks Screening
    Then "Interview" and "Orientation" show as done, with a check mark and the word Done

  @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
  Scenario: A person with no plan sees nothing to do
    Given a volunteer "Dev Shah" who is not on any screening plan
    And Dev is signed in to the portal
    When Dev clicks Screening
    Then he sees that he has no screening steps to do
    And listMyScreeningSteps answered an empty list

  @card:SCR-005 @ui @guest @security
  Scenario: Screening sends a signed-out visitor to Sign in
    Given nobody is signed in to the portal
    When a visitor opens Screening
    Then the portal shows Sign in
    And no signed-in operation is called

  @card:SCR-005 @ui @op:Screening.listMyScreeningSteps @guest @negative @security
  Scenario: An expired session on Screening goes back to Sign in
    Given Ana is signed in to the portal
    And Ana's session expires while Screening is open
    When Ana reloads Screening
    Then listMyScreeningSteps answers status 401
    And the portal clears the stored session and shows Sign in
    And the session key never appears in the page address, in the browser history, or in a log line

  @card:SCR-005 @ui @op:Screening.listMyScreeningSteps @guest @bulk
  Scenario: A long list of screening steps stays usable
    Given a volunteer "Ana Ruiz" on plans with 200 screening steps in all
    And Ana is signed in to the portal
    When Ana clicks Screening
    Then the list shows the steps a page at a time, steps to do first
    And Ana can reach every page and every step with the keyboard alone

  @card:SCR-005 @ui @guest @a11y
  Scenario: Screening works on a phone, zoomed in, and with the keyboard alone
    Given Ana is signed in to the portal
    When Ana opens Screening at 320 pixels wide, and again with the browser zoomed to 200%
    Then nothing is cut off and nothing scrolls sideways
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # SCR-006 Give a reference (public portal page)
  # ---------------------------------------------------------------------------------------------

  @card:SCR-006 @api @ui @op:Screening.getReferenceForm @op:Screening.submitReference @public
  Scenario: A referee fills in the form once
    Given a volunteer "Ana Ruiz" with a Reference requested from "Pat Lane", its link unused and not expired
    And nobody is signed in to the portal
    When Pat opens the link from the email, answers every question, and clicks Send
      """
      {{site}}/#/reference with the key after "#"; the page removes the key from the address bar
      """
    Then Pat sees a thank-you message
    And the Reference has Status "Received" with Pat's answers
    And no request the page sent carried a session field

  @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative
  Scenario: A used link cannot be used again
    Given a Reference from "Pat Lane" whose answers were already sent
    When Pat opens the same link again
    Then the page shows the message for "PW_Error_Scr_Link_Used"
    And no form is shown

  @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative
  Scenario: An expired link says to ask for a new one
    Given a Reference from "Pat Lane" whose Link Expires At was yesterday
    When Pat opens the link
    Then the page shows the message for "PW_Error_Scr_Link_Used" and tells Pat to ask the organization for a new link
    And no form is shown

  @card:SCR-006 @api @ui @op:Screening.submitReference @public @negative
  Scenario: A reference with a required answer missing says what to fix
    Given a Reference from "Pat Lane", its link unused and not expired
    When Pat opens the link, leaves a required question blank, and clicks Send
    Then the page shows the message for "PW_Error_Validation" next to the question
    And the Reference still has Status "Requested"

  @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative @security
  Scenario: Too many tries on the reference form says to wait
    Given the reference form's rate limit for Pat's address is reached
    When Pat opens the link
    Then the page shows the message for "PW_Error_Rate_Limited"

  @card:SCR-006 @ui @public @a11y
  Scenario: The reference form works on a phone, zoomed in, and with the keyboard alone
    Given a Reference from "Pat Lane", its link unused and not expired
    When Pat opens the form at 320 pixels wide, and again with the browser zoomed to 200%
    Then nothing is cut off and nothing scrolls sideways
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  @card:SCR-008 @api @op:Screening.enrollApprovedVolunteers @system
  Scenario: Intake can enroll an approved person even as the Automated Process user
    Given a Program "Food Bank" with an active Screening Plan "Food Bank basics" of 3 steps
    And "Ana Ruiz" has an Approved Application for "Food Bank"
    When the system calls Screening.enrollApprovedVolunteers for "Food Bank basics" and "Ana Ruiz", running as a user with no Portwood permission set
    Then Ana has 3 Screening Progress rows with Status "Not Started", each linked to her Application
    And a staff user with the "Portwood Coordinator" permission set group sees them on her record
