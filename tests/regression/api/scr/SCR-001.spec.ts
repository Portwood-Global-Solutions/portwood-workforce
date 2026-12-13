// Regression script for SCR-001 (API, through the Apex REST resources): Screening service: pipeline.
// Skeleton written by tools/generators/regression from the @card:SCR-001 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-001 Screening service: pipeline', () => {
    test.fixme('Save a screening plan and its ordered steps @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.savePlan
        // Given a coordinator
        // And a program "Youth Mentoring" with a role "Mentor"
        // When the coordinator saves a plan "Mentor Screening" for the role "Mentor" with three steps
        //   """
        //   { "draft": { "name": "Mentor Screening", "roleId": "{Mentor}", "steps": [
        //       { "name": "Interview", "stepType": "Interview", "sortOrder": 1, "required": true },
        //       { "name": "Two references", "stepType": "Reference", "sortOrder": 2, "required": true },
        //       { "name": "Background check", "stepType": "Background Check", "sortOrder": 3, "required": true } ] } }
        //   """
        // Then a Screening Plan "Mentor Screening" exists for the role "Mentor", Active
        // And it has 3 Screening Steps: "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3), each Required
        //   """
        //   Screening Plan = PW_Screening_Plan__c (Name, PW_Role__c, PW_Active__c)
        //   Screening Step = PW_Screening_Step__c (PW_Screening_Plan__c, Name, PW_Step_Type__c, PW_Order__c, PW_Required__c)
        //   """
        // And the answer is the saved plan with a planId and a stepId for each step
    });

    test.fixme('Saving a plan again changes its steps in place @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.savePlan
        // Given a coordinator
        // And a plan "Mentor Screening" with steps "Interview" (Order 1) and "Background check" (Order 2)
        // When the coordinator saves the plan with "Background check" moved to Order 1, "Interview" to Order 2, and a new step "Orientation" at Order 3
        // Then the plan has 3 Screening Steps in the order "Background check", "Interview", "Orientation"
        // And "Background check" and "Interview" keep their Ids
    });

    test.fixme('Save plan is refused: Add at least one step to the plan @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.savePlan @negative
        // Given a coordinator
        // And a role "Mentor"
        // When the coordinator saves a plan "Mentor Screening" for "Mentor" with no steps
        //   """
        //   { "draft": { "name": "Mentor Screening", "roleId": "{Mentor}", "steps": [] } }
        //   """
        // Then the call is refused with "PW_Error_Scr_Plan_Has_No_Steps"
        // And no Screening Plan is saved
    });

    test.fixme('Save plan is refused when the plan has no name @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.savePlan @negative
        // Given a coordinator
        // When the coordinator saves a plan with a blank name and one Interview step
        //   """
        //   { "draft": { "name": "", "steps": [ { "name": "Interview", "stepType": "Interview", "sortOrder": 1, "required": true } ] } }
        //   """
        // Then the call is refused with "PW_Error_Validation"
        // And no Screening Plan is saved
    });

    test.fixme(
        'Save plan changes nothing for a user without a Portwood permission set @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.savePlan @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Safety_Officer, PW_Chapter_Coordinator
            //   """
            // When that user saves a plan "Mentor Screening" with one Interview step
            // Then the call is refused
            // And no Screening Plan or Screening Step is saved
        }
    );

    test.fixme(
        'The Screening Board for one plan, volunteers grouped by step @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.getBoard
            // Given a coordinator
            // And a plan "Mentor Screening" with steps "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3)
            // And volunteers "Ana Ruiz" and "Ben Cole" on the plan who have not finished "Interview"
            // And a volunteer "Cara Diaz" on the plan who passed "Interview" 4 days ago and has not finished "Two references"
            // When the coordinator opens the board for "Mentor Screening"
            // Then the answer has 3 columns in step order: "Interview", "Two references", "Background check"
            // And the "Interview" column has cards for Ana and Ben
            // And the "Two references" column has a card for Cara with daysInStep 4
            // And the "Background check" column has no cards
        }
    );

    test.fixme('The board for a plan that was deleted is refused @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.getBoard @negative
        // Given a coordinator
        // And a plan "Old Plan" that was deleted
        // When the coordinator opens the board for "Old Plan"
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'Put volunteers on a plan (by hand, or on application approval) @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers
            // Given a coordinator
            // And a plan "Mentor Screening" with steps "Interview" and "Two references"
            // And volunteers "Ana Ruiz" and "Ben Cole"
            // When the coordinator puts Ana and Ben on "Mentor Screening"
            // Then Ana and Ben each have a Screening Progress record for "Interview" and for "Two references", each with Status "Not Started"
            //   """
            //   Screening Progress = PW_Volunteer_Screening__c (PW_Contact__c, PW_Screening_Step__c, PW_Status__c)
            //   """
            // And the answer has 2 RecordResults with success true
            // And Ana and Ben appear in the "Interview" column of the board
        }
    );

    test.fixme(
        "Approving an application puts the applicant on the role's plan @card:SCR-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers @system
            // Given a plan "Mentor Screening" for the role "Mentor" with steps "Interview" and "Two references"
            // And a volunteer "Ana Ruiz" with an Application for "Mentor" that was just approved
            // When the system puts Ana on "Mentor Screening" for her approved application
            // Then Ana has a Screening Progress record for each step of "Mentor Screening", each linked to her Application
            //   """
            //   PW_Volunteer_Screening__c.PW_Application__c = Ana's PW_Application__c
            //   """
        }
    );

    test.fixme(
        'A plan with a background check step leaves the check to a safety officer @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers @system
            // Given a plan "Mentor Screening" with steps "Interview" and "Background check" (Type "Background Check")
            // And the background check slot is ready
            // And a volunteer "Ana Ruiz"
            // When the system puts Ana on "Mentor Screening"
            // Then Ana has a Screening Progress record for "Background check" with Status "Not Started"
            // And no Background Check is made for Ana and ProviderSlots.requestBackgroundChecks is not called
            // And a Safety Officer starts the check from the Background Checks screen"
        }
    );

    test.fixme('Screening plans with their program or role @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.listPlans
        // Given a coordinator
        // And a plan "Mentor Screening" for the role "Mentor" with 3 steps and 2 people in progress
        // And a plan "Pantry Screening" for the program "Food Rescue" with 1 step and nobody in progress
        // And an inactive plan "Old Plan"
        // When the coordinator lists the plans
        // Then the answer has 3 ScreeningPlanViews: "Mentor Screening" with roleName "Mentor", stepCount 3, inProgress 2, and "Pantry Screening" with programName "Food Rescue", stepCount 1, inProgress 0, both active
        // And "Old Plan" comes last with active false
        // And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU
    });

    test.fixme(
        'A background check step is decided only by a safety officer @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.decideSteps @negative @security
            // Given a coordinator
            // And a volunteer "Ana Ruiz" on "Mentor Screening" with "Background check" (Type "Background Check") Not Started
            // When the coordinator passes Ana's "Background check"
            // Then the call is refused with "PW_Error_Scr_Check_Step_Locked"
            // And Ana's "Background check" is still Not Started
            // And the same decision by a Safety Officer passes the step
        }
    );

    test.fixme(
        'Enroll volunteers is refused: This person is already on this plan @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers @negative
            // Given a coordinator
            // And a plan "Mentor Screening"
            // And a volunteer "Ana Ruiz" who is already on "Mentor Screening"
            // When the coordinator puts Ana on "Mentor Screening" again
            // Then the call is refused with "PW_Error_Scr_Already_Enrolled"
            // And Ana still has exactly one Screening Progress record per step of the plan
        }
    );

    test.fixme('Enroll volunteers is refused for more than 200 people @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers @negative
        // Given a coordinator
        // And a plan "Mentor Screening"
        // And 201 volunteers
        // When the coordinator puts all 201 volunteers on "Mentor Screening" in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Screening Progress record is created
    });

    test.fixme('Put 200 volunteers on a plan in one call @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.enrollVolunteers @bulk
        // Given a coordinator
        // And a plan "Mentor Screening" with steps "Interview" and "Two references"
        // And 200 volunteers
        // When the coordinator puts all 200 volunteers on "Mentor Screening"
        // Then 400 Screening Progress records exist, two for each volunteer, each with Status "Not Started"
        // And the answer has 200 RecordResults with success true
        // And the call stays within 3 SOQL queries, 1 DML statement, and 1500 ms of CPU
    });

    test.fixme('Pass, fail, or waive volunteers on a step @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.decideSteps
        // Given a coordinator
        // And a plan "Mentor Screening" with steps "Interview" and "Two references"
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" on the plan, each with "Interview" In Progress
        // When the coordinator passes Ana, fails Ben with the note "Not a fit for one-on-one work", and waives Cara on "Interview" in one decision each
        //   """
        //   Three StepDecisions: { "volunteerScreeningIds": [Ana's Interview], "status": "Passed" },
        //   { "volunteerScreeningIds": [Ben's Interview], "status": "Failed", "note": "Not a fit for one-on-one work" },
        //   { "volunteerScreeningIds": [Cara's Interview], "status": "Waived" }; the harness sends them as three calls
        //   """
        // Then Ana's "Interview" has Status "Passed", Completed On today, and Reviewer the coordinator
        // And Ben's "Interview" has Status "Failed" and Staff Notes "Not a fit for one-on-one work"
        // And Cara's "Interview" has Status "Waived"
        //   """
        //   PW_Volunteer_Screening__c (PW_Status__c, PW_Completed_On__c, PW_Reviewer__c, PW_Notes__c)
        //   """
        // And each answer is the updated ScreeningCard
    });

    test.fixme('A step decision must be pass, fail, or waive @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.decideSteps @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz" with "Interview" In Progress
        // When the coordinator decides Ana's "Interview" with status "Not Started"
        // Then the call is refused with "PW_Error_Validation"
        // And Ana's "Interview" is still In Progress
    });

    test.fixme('A step decision is refused for more than 200 people @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.decideSteps @negative
        // Given a coordinator
        // And 201 volunteers with "Interview" In Progress
        // When the coordinator passes all 201 on "Interview" in one decision
        // Then the call is refused with "PW_Error_Too_Many"
        // And every "Interview" is still In Progress
    });

    test.fixme('Pass 200 volunteers on a step in one decision @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.decideSteps @bulk
        // Given a coordinator
        // And 200 volunteers on "Mentor Screening" with "Orientation" In Progress
        // When the coordinator passes all 200 on "Orientation" in one decision
        // Then all 200 have "Orientation" with Status "Passed" and Completed On today
        // And the answer has 200 ScreeningCards
        // And the call stays within 4 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'Book an interview and email the volunteer with a calendar file @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.scheduleInterview
            // Given a coordinator
            // And a volunteer "Ana Ruiz" with an email address on "Mentor Screening", her "Interview" Not Started
            // When the coordinator books Ana's interview for next Tuesday at 10:00 for 30 minutes at "Main Office, Room 2"
            //   """
            //   { "request": { "volunteerScreeningId": "{Ana's Interview}", "startsAt": "<next Tuesday 10:00 in the org's time zone>", "durationMinutes": 30, "place": "Main Office, Room 2" } }
            //   """
            // Then Ana's "Interview" has Status "In Progress"
            // And her Screening Progress has Interview At next Tuesday 10:00, Interview Length (Minutes) 30, and Interview Place "Main Office, Room 2"
            //   """
            //   PW_Volunteer_Screening__c (PW_Interview_At__c, PW_Interview_Minutes__c, PW_Interview_Place__c)
            //   """
            // And an "Interview booked" email (PW_Interview_Booked) is queued for Ana with a calendar file for next Tuesday 10:00 to 10:30 at "Main Office, Room 2"
            // And the answer is Ana's ScreeningCard with status "In Progress"
        }
    );

    test.fixme(
        'Booking an interview for a progress record that was deleted is refused @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.scheduleInterview @negative
            // Given a coordinator
            // And a Screening Progress record that was deleted
            // When the coordinator books an interview on it for next Tuesday at 10:00 for 30 minutes
            // Then the call is refused with "PW_Error_Not_Found"
            // And no email is queued
        }
    );

    test.fixme('Booking an interview in the past is refused @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.scheduleInterview @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz" with "Interview" Not Started
        // When the coordinator books Ana's interview for yesterday at 10:00 for 30 minutes
        // Then the call is refused with "PW_Error_Validation"
        // And no email is queued
    });

    test.fixme(
        'Whether each volunteer has passed every required step for each role (Eligibility calls this) @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.getClearance @system
            // Given a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check" and an optional step "Orientation"
            // And a role "Sorter" with no screening plan
            // And a volunteer "Ana Ruiz" who passed "Interview" and was waived on "Background check"
            // And a volunteer "Ben Cole" who passed "Interview" and has "Background check" In Progress
            // When the system asks for clearance for Ana and Ben for the roles "Mentor" and "Sorter"
            // Then the answer has 4 ClearanceViews
            // And Ana is cleared for "Mentor" with no missing steps
            // And Ben is not cleared for "Mentor", with missingSteps ["Background check"]
            // And Ana and Ben are both cleared for "Sorter"
        }
    );

    test.fixme("A person not on a role's plan is not cleared for it @card:SCR-001", { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.getClearance
        // Given a coordinator
        // And a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check"
        // And a volunteer "Dev Shah" who is not on any plan
        // When the coordinator asks for clearance for Dev for "Mentor"
        // Then Dev is not cleared for "Mentor", with missingSteps ["Interview", "Background check"]
    });

    test.fixme('Clearance is refused for more than 50 roles at once @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.getClearance @system @negative
        // Given a volunteer "Ana Ruiz"
        // And 51 roles
        // When the system asks for clearance for Ana for all 51 roles
        // Then the call is refused with "PW_Error_Too_Many"
    });

    test.fixme('Clearance for 200 volunteers in one call @card:SCR-001', { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.getClearance @system @bulk
        // Given a plan "Mentor Screening" for the role "Mentor" with required steps "Interview" and "Background check"
        // And 200 volunteers on the plan, 100 who passed both steps and 100 who passed only "Interview"
        // When the system asks for clearance for all 200 volunteers for "Mentor"
        // Then the answer has 200 ClearanceViews: 100 cleared and 100 not cleared with missingSteps ["Background check"]
        // And the call stays within 5 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });

    test.fixme("The signed-in volunteer's progress through screening @card:SCR-001", { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest
        // Given a plan "Mentor Screening" with steps "Interview" (Order 1), "Two references" (Order 2), and "Background check" (Order 3)
        // And a volunteer "Ana Ruiz" who passed "Interview" and has "Two references" and "Background check" Not Started
        // And a volunteer "Ben Cole" on the same plan who failed "Interview"
        // And Ana is signed in to the portal
        // When Ana asks for her screening steps
        //   """
        //   POST /services/apexrest/portwood/v1/screening/listMyScreeningSteps  { "session": "<Ana's session key>" }
        //   """
        // Then the answer has 3 MyScreeningSteps in step order: "Interview" Passed, "Two references" Not Started, "Background check" Not Started
        // And the steps still to do carry an actionKey that says what to do next
        // And nothing of Ben's is in the answer
        // And no answer carries staff notes, reviewer names, or background check results
    });

    test.fixme(
        'Screening pipeline refuses a missing, expired, or forged session @card:SCR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest @negative @security
            // Given a volunteer "Ana Ruiz" on "Mentor Screening"
            // When each of these sessions asks for screening steps:
            //   | session                                                    |
            //   | no session                                                 |
            //   | a blank session                                            |
            //   | an expired session for Ana                                 |
            //   | a revoked session for Ana                                  |
            //   | a forged session                                           |
            //   | a session for Ana without the self scope (a kiosk session) |
            // Then every call is refused with "PW_Error_Not_Authorized" with status 401
            // And no query runs after the session check
        }
    );

    test.fixme("A volunteer cannot ask for someone else's screening steps @card:SCR-001", { tag: '@api' }, async () => {
        // Tags: @card:SCR-001 @api @op:Screening.listMyScreeningSteps @guest @negative @security
        // Given volunteers "Ana Ruiz" and "Ben Cole", both on "Mentor Screening"
        // And Ana is signed in to the portal
        // When Ana asks for her screening steps with Ben's Contact Id added to the request body
        //   """
        //   { "session": "<Ana's session key>", "contactId": "{Ben Cole}" }
        //   """
        // Then the call is refused with status 400, because the body has a field the operation does not take
        // And nothing of Ben's is in the answer
    });
});
