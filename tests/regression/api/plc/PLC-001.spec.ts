// Regression script for PLC-001 (API, through the Apex REST resources): Placements service.
// Skeleton written by tools/generators/regression from the @card:PLC-001 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLC-001 Placements service', () => {
    test.fixme('Save a placement @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.savePlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // When "Casey Coordinator" calls Placements.savePlacement with:
        //   """json
        //   {
        //     "draft": {
        //       "contactId": "{Contact Ava Reed}",
        //       "roleId": "{Role Mentor}",
        //       "supervisorUserId": "{User Morgan Supervisor}",
        //       "scheduleText": "Tuesdays 4 to 6 pm",
        //       "startDate": "{today}",
        //       "endDate": "{6 months from today}",
        //       "hoursPerWeek": 2
        //     }
        //   }
        //   """
        // Then the call succeeds and returns a PlacementView with status "Proposed", roleName "Mentor", and supervisorName "Morgan Supervisor"
        // And one Placement (PW_Placement__c) is saved with:
        //   | field                                  | value               |
        //   | Person (PW_Contact__c)                 | Ava Reed            |
        //   | Role (PW_Role__c)                      | Mentor              |
        //   | Staff Supervisor (PW_Supervisor_User__c) | Morgan Supervisor |
        //   | Schedule (PW_Schedule__c)              | Tuesdays 4 to 6 pm  |
        //   | Start Date (PW_Start_Date__c)          | today               |
        //   | End Date (PW_End_Date__c)              | 6 months from today |
        //   | Hours per Week (PW_Hours_Per_Week__c)  | 2                   |
    });

    test.fixme(
        'Save placement updates an existing placement when its Id is given @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.savePlacement
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Schedule "Tuesdays 4 to 6 pm"
            // When "Casey Coordinator" calls Placements.savePlacement with placementId of "P-1" and scheduleText "Thursdays 3 to 5 pm"
            // Then the call succeeds
            // And "Ava Reed" still has exactly one Placement in Role "Mentor", with Schedule "Thursdays 3 to 5 pm"
        }
    );

    test.fixme(
        'Save placement is refused when an answer is missing or wrong @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.savePlacement @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And these cases, each tried on its own:
            //   | problem                                   |
            //   | startDate is missing                      |
            //   | endDate is before startDate               |
            //   | scheduleText is blank                     |
            //   | scheduleText is 256 characters long       |
            //   | hoursPerWeek is -4                        |
            // When "Casey Coordinator" calls Placements.savePlacement with a draft for "Ava Reed" in Role "Mentor" where the case's problem
            // Then the call is refused with "PW_Error_Validation"
            // And no Placement is saved
        }
    );

    test.fixme(
        'Save placement is refused: This person already has this commitment on those dates @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.savePlacement @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" from 1 month ago to 5 months from today
            // When "Casey Coordinator" calls Placements.savePlacement with a new draft for "Ava Reed" in Role "Mentor" from today to 6 months from today
            // Then the call is refused with "PW_Error_Plc_Overlap"
            // And "Ava Reed" still has exactly one Placement in Role "Mentor"
        }
    );

    test.fixme('Save placement runs in user mode @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.savePlacement @negative @security
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls Placements.savePlacement with a complete draft for "Ava Reed" in Role "Mentor"
        // Then the call is refused
        // And no Placement is saved
    });

    test.fixme('Placements for staff @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.listPlacements
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And these Placements in Role "Mentor":
        //   | Person   | Status    | Staff Supervisor  |
        //   | Ava Reed | Active    | Morgan Supervisor |
        //   | Ben Ortiz | Active   | Casey Coordinator |
        //   | Cy Lane  | Ended     | Morgan Supervisor |
        // And "Ava Reed" has Time Entries of 3 and 2 hours against her Placement this term
        // When "Casey Coordinator" calls Placements.listPlacements with:
        //   """json
        //   { "filter": { "statuses": ["Active"], "roleIds": [], "supervisorUserId": "{User Morgan Supervisor}" } }
        //   """
        // Then the call succeeds and returns 1 PlacementView
        // And that PlacementView has contactName "Ava Reed" and hoursThisTerm 5
    });

    test.fixme('List placements is refused for a filter with a bad status @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.listPlacements @negative
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // When "Casey Coordinator" calls Placements.listPlacements with statuses ["Someday"]
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('List 200 placements in one call @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.listPlacements @bulk
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And 200 Placements with Status "Active" in Role "Mentor", each with 2 Time Entries
        // When "Casey Coordinator" calls Placements.listPlacements with statuses ["Active"]
        // Then the call returns 200 PlacementViews
        // And the call uses at most 3 SOQL queries, 0 DML statements, and 1000 ms of CPU
    });

    test.fixme('End a placement on a date @card:PLC-001', { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.endPlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active" and no End Date
        // When "Casey Coordinator" calls Placements.endPlacement with:
        //   """json
        //   { "placementId": "{Placement P-1}", "endDate": "{today}", "reason": "Moved Away" }
        //   """
        // Then the call succeeds and returns a PlacementView with status "Ended", endReason "Moved Away", and endDate today
        // And Placement "P-1" has Status "Ended", End Reason (PW_End_Reason__c) "Moved Away", and End Date today
    });

    test.fixme(
        'End placement is refused for an Id that is not a placement @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.endPlacement @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // When "Casey Coordinator" calls Placements.endPlacement with the Id of a deleted Placement and endDate today
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme(
        'End placement is refused when the end date is before the start date @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.endPlacement @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" with Start Date 1 month ago
            // When "Casey Coordinator" calls Placements.endPlacement for "P-1" with endDate 2 months ago
            // Then the call is refused with "PW_Error_Validation"
            // And Placement "P-1" keeps its Status and End Date
        }
    );

    test.fixme("The signed-in volunteer's placements (My Commitments) @card:PLC-001", { tag: '@api' }, async () => {
        // Tags: @card:PLC-001 @api @op:Placements.listMyCommitments @guest
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" and Schedule "Tuesdays 4 to 6 pm"
        // And a volunteer "Ben Ortiz" with an Active Placement in Role "Mentor"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/placements/listMyCommitments
        // Then the answer is HTTP 200 with 1 PlacementView
        // And that PlacementView has roleName "Mentor" and scheduleText "Tuesdays 4 to 6 pm"
        // And no PlacementView belongs to "Ben Ortiz"
    });

    test.fixme(
        'The signed-in volunteer logs hours against their own placement, for the supervisor to approve @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active" and Staff Supervisor "Morgan Supervisor"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with:
            //   """json
            //   { "entry": { "placementId": "{Placement P-1}", "entryDate": "{yesterday}", "hours": 3, "description": "Homework help" } }
            //   """
            // Then the answer is HTTP 200 with a TimeEntryView whose hours is 3 and status is "Pending"
            // And one Time Entry (PW_Time_Entry__c) is saved with:
            //   | field                          | value         |
            //   | Person (PW_Contact__c)         | Ava Reed      |
            //   | Placement (PW_Placement__c)    | P-1           |
            //   | Date (PW_Date__c)              | yesterday     |
            //   | Hours (PW_Hours__c)            | 3             |
            //   | What Was Done (PW_Description__c) | Homework help |
            //   | Status (PW_Status__c)          | Pending       |
        }
    );

    test.fixme(
        'Log my placement hours is refused: This commitment has ended. Ask your coordinator to renew it @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 2 hours on yesterday for "P-1"
            // Then the answer is HTTP 400 with label key "PW_Error_Plc_Ended"
            // And no Time Entry is saved
        }
    );

    test.fixme(
        'Log my placement hours is refused when the hours do not fit in one day @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 25 hours on yesterday for "P-1"
            // Then the answer is HTTP 400 with label key "PW_Error_Hrs_Hours_Too_High"
            // And no Time Entry is saved
        }
    );

    test.fixme(
        "A volunteer cannot log hours against someone else's placement @card:PLC-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.logMyPlacementHours @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a volunteer "Ben Ortiz" with an Active Placement "P-2" in Role "Mentor"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/placements/logMyPlacementHours with 2 hours on yesterday for "P-2"
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no Time Entry is saved
        }
    );

    test.fixme(
        'Placements core refuses a missing, expired, or forged session @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
            // And these cases, each tried on its own:
            //   | operation           | session                                                                   |
            //   | listMyCommitments   | no session                                                                |
            //   | listMyCommitments   | a blank session                                                           |
            //   | listMyCommitments   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | listMyCommitments   | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | listMyCommitments   | a forged session key that matches no Portal Session                       |
            //   | logMyPlacementHours | no session                                                                |
            //   | logMyPlacementHours | a blank session                                                           |
            //   | logMyPlacementHours | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | logMyPlacementHours | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | logMyPlacementHours | a forged session key that matches no Portal Session                       |
            //   | logMyPlacementHours | a portal session with Sign-In Type "Kiosk" (no self scope)                |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/placements/the case's operation with that session
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Placements service
            // And no Time Entry is saved
        }
    );

    test.fixme(
        'Weekly, tell coordinators about placements ending in the next 30 days @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.remindEndingPlacements @system
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And a Placement for "Ava Reed" in Role "Mentor" with Status "Active", Staff Supervisor "Morgan Supervisor", and End Date 20 days from today
            // And a Placement for "Ben Ortiz" in Role "Mentor" with Status "Active" and End Date 45 days from today
            // And a Placement for "Cy Lane" in Role "Mentor" with Status "Ended" and End Date 10 days from today
            // When the system calls Placements.remindEndingPlacements with asOf today
            // Then the call returns 1
            // And a Message with template PW_Placement_Ending is logged for staff recipient "Morgan Supervisor" with Related Record ID set to "Ava Reed"'s Placement
            // And no Message is logged for the Placements of "Ben Ortiz" or "Cy Lane"
        }
    );

    test.fixme(
        'The placement reminder job handles 200 placements in one batch @card:PLC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-001 @api @op:Placements.remindEndingPlacements @system @bulk
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And 200 Placements with Status "Active" and End Dates in the next 30 days
            // When PW_PlacementReminderJob runs one batch of 200
            // Then the batch uses at most 2 SOQL queries, 1 DML statement, and 2000 ms of CPU
            // And the batch returns 200
        }
    );
});
