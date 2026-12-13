// Regression script for ASG-013 (API, through the Apex REST resources): Portal assignment service: my schedule and cancel.
// Skeleton written by tools/generators/regression from the @card:ASG-013 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-013 Portal assignment service: my schedule and cancel', () => {
    test.fixme('The signed-in person cancels one of their own shifts @card:ASG-013', { tag: '@api' }, async () => {
        // Tags: @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest
        // Given a volunteer "Ana Ruiz" signed in to the portal
        // And a Confirmed Assignment for Ana on a Shift "Saturday Food Sort" in 5 days
        // When Ana cancels that Assignment with reason "Family event"
        // Then the answer has Status "Cancelled"
        // And Ana's Assignment has Status "Cancelled", Cancelled On today, and Cancel Reason "Family event"
        // And a PW_Assignment_Changed__e event is published with Old Status "Confirmed"
        // And a PW_Booking_Cancelled email is queued for Ana
        // And Waitlist.promoteNext is queued for "Saturday Food Sort"
        // And the call stays within 5 SOQL queries and 1 DML statement
    });

    test.fixme(
        'Cancel my assignment is refused: This shift starts too soon to cancel here. Call your coordinator @card:ASG-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest @negative
            // Given a volunteer "Ana Ruiz" signed in to the portal
            // And Portwood Settings has Cancel Cutoff (Hours Before) 2, the default
            // And a Confirmed Assignment for Ana on a Shift "Saturday Food Sort" that starts in 90 minutes
            // When Ana cancels that Assignment
            // Then the call is refused with "PW_Error_Asg_Too_Late_To_Cancel" and status 400
            // And Ana's Assignment still has Status "Confirmed"
        }
    );

    test.fixme("A volunteer cannot cancel another person's assignment @card:ASG-013", { tag: '@api' }, async () => {
        // Tags: @card:ASG-013 @api @op:Assignment.cancelMyAssignment @guest @negative @security
        // Given volunteers "Ana Ruiz" and "Ben Cole"
        // And a Confirmed Assignment for Ben on a Shift "Saturday Food Sort" in 5 days
        // And Ana is signed in to the portal
        // When Ana cancels Ben's Assignment by its Id
        // Then the call is refused with "PW_Error_Not_Authorized"
        // And Ben's Assignment still has Status "Confirmed"
        // And no PW_Assignment_Changed__e event is published
    });

    test.fixme(
        "The signed-in person's shifts in a date range (My Schedule, My Dashboard) @card:ASG-013",
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-013 @api @op:Assignment.listMySchedule @guest
            // Given a volunteer "Ana Ruiz" signed in to the portal
            // And Ana has a Confirmed Assignment in 3 days, a Waitlisted Assignment in 10 days, and a Confirmed Assignment in 60 days
            // And another volunteer "Ben Cole" has a Confirmed Assignment in 3 days
            // When Ana lists her schedule from today to 30 days from today
            // Then the answer has Ana's two lines, in date order, with their Status
            // And no line belongs to Ben
            // And the call stays within 2 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'My schedule is refused when the end date is before the start date @card:ASG-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-013 @api @op:Assignment.listMySchedule @guest @negative
            // Given a volunteer "Ana Ruiz" signed in to the portal
            // When Ana lists her schedule from 30 days from today to today
            // Then the call is refused with "PW_Error_Validation" and status 400
        }
    );

    test.fixme(
        'The roster of a shift the signed-in lead leads today, first-timers flagged @card:ASG-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-013 @api @op:Assignment.listLedRoster @lead
            // Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
            // And Confirmed Assignments on the shift for "Ana Ruiz", who has 4 Shifts Completed, and "Ben Cole", who has none
            // And Lee is signed in with lead tools
            // When Lee opens the roster for the shift
            // Then the answer lists Ana and Ben
            // And Ben's line has firstShift true and Ana's has firstShift false
            // And the call stays within 4 SOQL queries and 0 DML statements
        }
    );

    test.fixme('A lead cannot open the roster of a shift they do not lead @card:ASG-013', { tag: '@api' }, async () => {
        // Tags: @card:ASG-013 @api @op:Assignment.listLedRoster @lead @negative @security
        // Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Ono"
        // And a shift lead "Lee Grant" signed in with lead tools
        // When Lee opens the roster for "Sunday Pantry"
        // Then the call is refused with "PW_Error_Not_Authorized"
        // And the answer holds no names from the roster
    });

    test.fixme(
        'My schedule, cancel, and the lead roster refuse a missing, expired, or forged session @card:ASG-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-013 @api @op:Assignment.cancelMyAssignment @op:Assignment.listMySchedule @op:Assignment.listLedRoster @guest @lead @negative @security
            // Given an open Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
            // And a Confirmed Assignment on it for "Ana Ruiz"
            // And these sessions:
            //   | session                                  |
            //   | no session                               |
            //   | a blank session                          |
            //   | an expired session                       |
            //   | a revoked session                        |
            //   | a forged session                         |
            //   | a Kiosk session without the self scope   |
            // When cancelMyAssignment, listMySchedule, and listLedRoster are called with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
            // And no Assignment changes and no PW_Assignment_Changed__e event is published
            // But listLedRoster with Ana's session (self scope, no lead scope) also answers status 401
        }
    );
});
