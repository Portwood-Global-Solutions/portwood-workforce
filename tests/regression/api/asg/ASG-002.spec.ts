// Regression script for ASG-002 (API, through the Apex REST resources): Assignment service: portal.
// Skeleton written by tools/generators/regression from the @card:ASG-002 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-002 Assignment service: portal', () => {
    test.fixme(
        'The signed-in person claims an open shift; a full shift puts them on the waitlist @card:ASG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShift @guest
            // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
            // And an open Shift "Saturday Food Sort" tomorrow with 3 People Needed and 1 Confirmed Assignment
            // And a full Shift "Sunday Pantry" in 2 days with 1 People Needed and 1 Confirmed Assignment
            // And Portwood Settings has Waitlists On checked
            // When Ana claims "Saturday Food Sort"
            // Then the answer has Status "Confirmed" and an assignmentId
            // And Ana has an Assignment on the shift with Status "Confirmed" and Source "Portal"
            // And a PW_Shift_Confirmation email is queued for Ana
            // And a PW_Assignment_Changed__e event is published for the new Assignment
            // And when Ana claims "Sunday Pantry" the answer has Status "Waitlisted" and waitlistPosition 1
            // And each call stays within 12 SOQL queries and 2 DML statements
        }
    );

    test.fixme(
        'A group leader or household manager books members of their own group or family onto one shift @card:ASG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest
            // Given a Volunteer Group "Ruiz Family" with Group Type "Family" whose Leader is "Ana Ruiz"
            //   """
            //   Volunteer Group = PW_Volunteer_Group__c (PW_Leader__c, PW_Group_Type__c)
            //   Group Member = PW_Group_Member__c (PW_Volunteer_Group__c, PW_Contact__c, PW_Member_Type__c)
            //   """
            // And Group Members "Luis Ruiz" (Member) and "Mia Ruiz" (Minor, age 15, with a Guardian waiver signed by Ana)
            // And an open Shift "Park Cleanup" tomorrow with 10 People Needed and Minimum Age 14 on its Role
            // And Ana is signed in to the portal
            // When Ana books Luis and Mia onto "Park Cleanup"
            // Then the answer has one result per member, each with Status "Confirmed"
            // And Luis and Mia each have an Assignment on the shift with Group "Ruiz Family" and Source "Portal"
            // And a PW_Assignment_Changed__e event is published for each new Assignment
            // And the call stays within 14 SOQL queries and 2 DML statements
        }
    );

    test.fixme('A group leader cannot book someone outside their group @card:ASG-002', { tag: '@api' }, async () => {
        // Tags: @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @negative @security
        // Given a Volunteer Group "Ruiz Family" whose Leader is "Ana Ruiz", with Group Member "Luis Ruiz"
        // And a volunteer "Zoe Park" who is in no group of Ana's
        // And an open Shift "Park Cleanup" tomorrow
        // And Ana is signed in to the portal
        // When Ana books Luis and Zoe onto "Park Cleanup"
        // Then the call is refused with "PW_Error_Asg_Not_Your_Member" and status 400
        // And neither Luis nor Zoe has an Assignment on the shift
    });

    test.fixme('A member who is not eligible comes back with the reason @card:ASG-002', { tag: '@api' }, async () => {
        // Tags: @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @negative
        // Given a Volunteer Group "Ruiz Family" whose Leader is "Ana Ruiz", with Group Member "Mia Ruiz", age 12
        // And an open Shift "Warehouse Sort" tomorrow whose Role has Minimum Age 16
        // And Ana is signed in to the portal
        // When Ana books Mia onto "Warehouse Sort"
        // Then the call is refused with "PW_Error_Asg_Not_Eligible", or Mia's result has a blocking reason with code "BelowMinimumAge"
        // And Mia has no Assignment on the shift
    });

    test.fixme(
        "Claim shift is refused: You can't take this shift yet. See what's missing below @card:ASG-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
            // Given an Active volunteer "Ana Ruiz" with no Waiver Signature, signed in to the portal
            // And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
            // When Ana claims the shift
            // Then the call is refused with "PW_Error_Asg_Not_Eligible" and status 400
            // And Ana has no Assignment on the shift
        }
    );

    test.fixme(
        'Claim shift is refused: You already have a shift at that time @card:ASG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
            // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
            // And Ana has a Confirmed Assignment tomorrow from 9:00 to 12:00
            // And an open Shift "Sorting Line" tomorrow from 10:00 to 13:00
            // When Ana claims "Sorting Line"
            // Then the call is refused with "PW_Error_Asg_Overlap" and status 400
            // And Ana has no Assignment on "Sorting Line"
        }
    );

    test.fixme('Claim shift is refused for a shift that does not exist @card:ASG-002', { tag: '@api' }, async () => {
        // Tags: @card:ASG-002 @api @op:Assignment.claimShift @guest @negative
        // Given an Active volunteer "Ana Ruiz" signed in to the portal
        // And a Shift that was deleted
        // When Ana claims the deleted shift's Id
        // Then the call is refused with "PW_Error_Not_Found" and status 404
        // And no Assignment is created
    });

    test.fixme(
        'Assignment portal refuses a missing, expired, or forged session @card:ASG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShift @op:Assignment.claimShiftForMembers @guest @negative @security
            // Given an open Shift "Saturday Food Sort" today
            // And these sessions:
            //   | session                                  |
            //   | no session                               |
            //   | a blank session                          |
            //   | an expired session                       |
            //   | a revoked session                        |
            //   | a forged session                         |
            //   | a Kiosk session without the self scope   |
            // When claimShift and claimShiftForMembers are called with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
            // And no Assignment changes and no PW_Assignment_Changed__e event is published
        }
    );

    test.fixme(
        'A group leader books 50 members onto one shift in one call @card:ASG-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-002 @api @op:Assignment.claimShiftForMembers @guest @bulk
            // Given a Volunteer Group "Acme Volunteers" with Group Type "Company Team" whose Leader is "Ana Ruiz"
            // And 50 eligible Group Members, made by the factory
            // And an open Shift "Warehouse Blitz" tomorrow with 60 People Needed
            // And Ana is signed in to the portal
            // When Ana books all 50 members onto the shift
            // Then 50 Assignments exist on the shift with Status "Confirmed" and Group "Acme Volunteers"
            // And the call stays within 14 SOQL queries, 2 DML statements, and 2500 ms of CPU
        }
    );
});
