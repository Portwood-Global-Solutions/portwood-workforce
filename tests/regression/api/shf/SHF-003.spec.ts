// Regression script for SHF-003 (API, through the Apex REST resources): Shift generation service: calendar.
// Skeleton written by tools/generators/regression from the @card:SHF-003 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-003 Shift generation service: calendar', () => {
    test.fixme('Make one shift by hand @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.createShift
        // Given a coordinator
        // And a Role "Sorter" in program "Food Rescue", a location "Main Warehouse", and a lead volunteer "Ben Cole"
        // When the coordinator makes a shift:
        //   """
        //   { "draft": {
        //       "roleId": "{Sorter}",
        //       "startsAt": "<tomorrow 09:00 local>",
        //       "endsAt": "<tomorrow 12:00 local>",
        //       "capacity": 5,
        //       "locationId": "{Main Warehouse}",
        //       "visibility": "Volunteers Only",
        //       "leadContactId": "{Ben Cole}" } }
        //   """
        // Then a Shift exists for "Sorter" tomorrow from 9:00 to 12:00 with People Needed 5, Status "Open", Who Can See It "Volunteers Only", and Lead Volunteer "Ben Cole"
        //   """
        //   PW_Shift__c (PW_Role__c, PW_Start__c, PW_End__c, PW_Capacity__c, PW_Status__c, PW_Visibility__c, PW_Lead_Contact__c, PW_Location__c)
        //   """
        // And the answer is a ShiftView with roleName "Sorter", programName "Food Rescue", filled 0, openSpots 5, locationName "Main Warehouse", and leadName "Ben Cole"
    });

    test.fixme('Create shift is refused: This shift ends before it starts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.createShift @negative
        // Given a coordinator
        // And a Role "Sorter"
        // When the coordinator makes a shift for "Sorter" tomorrow starting at 12:00 and ending at 9:00
        // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
        // And no Shift is saved
    });

    test.fixme('Create shift is refused when nobody is needed @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.createShift @negative
        // Given a coordinator
        // And a Role "Sorter"
        // When the coordinator makes a shift for "Sorter" tomorrow from 9:00 to 12:00 with capacity 0
        // Then the call is refused with "PW_Error_Validation"
        // And no Shift is saved
    });

    test.fixme(
        'Create shift changes nothing for a user without a Portwood permission set @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.createShift @negative @security
            // Given a user with no Portwood permission set
            // And a Role "Sorter"
            // When that user makes a shift for "Sorter" tomorrow from 9:00 to 12:00
            // Then the call is refused
            // And no Shift is saved
        }
    );

    test.fixme('Make a shift with 200 shifts already on the role @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.createShift @bulk
        // Given a coordinator
        // And a Role "Sorter" with 200 shifts already
        // When the coordinator makes one more shift for "Sorter"
        // Then the role has 201 shifts
        // And the call stays within 3 SOQL queries, 1 DML statement, and 500 ms of CPU
    });

    test.fixme(
        'Shifts for the calendar, colored by fill rate on the screen @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.listCalendar
            // Given a coordinator
            // And programs "Food Rescue" and "Garden Days"
            // And these shifts this week:
            //   | Shift       | Program     | Role   | Day      | People Needed | Confirmed | Status    |
            //   | Sat Sort    | Food Rescue | Sorter | Saturday | 6             | 6         | Full      |
            //   | Sun Sort    | Food Rescue | Sorter | Sunday   | 6             | 2         | Open      |
            //   | Wed Weeding | Garden Days | Weeder | Wednesday| 4             | 0         | Open      |
            // And a "Food Rescue" shift next month
            // When the coordinator asks for this week's calendar for "Food Rescue"
            // Then the answer has 2 ShiftViews: "Sat Sort" with filled 6 and openSpots 0 and status "Full", and "Sun Sort" with filled 2 and openSpots 4
            // And neither "Wed Weeding" nor next month's shift is in the answer
        }
    );

    test.fixme(
        'The calendar is refused when the range ends before it starts @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.listCalendar @negative
            // Given a coordinator
            // When the coordinator asks for the calendar from next Monday to last Monday
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('A month with 200 shifts loads inside the budget @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.listCalendar @bulk
        // Given a coordinator
        // And 200 shifts this month across 4 programs, each with Assignments
        // When the coordinator asks for this month's calendar
        // Then the answer has 200 ShiftViews
        // And the call stays within 2 SOQL queries, 0 DML statements, 1500 ms of CPU, and 5000 rows
    });

    test.fixme(
        'Change time, place, capacity, role, or visibility for many shifts at once (also drag to reschedule) @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.updateShifts
            // Given a coordinator
            // And three "Sorter" shifts next week from 9:00 to 12:00 with People Needed 6 at "Main Warehouse"
            // And a volunteer "Ana Ruiz" with a Confirmed Assignment on the first of them
            // And a location "North Warehouse"
            // When the coordinator changes all three shifts at once:
            //   """
            //   { "change": { "shiftIds": ["{Shift 1}", "{Shift 2}", "{Shift 3}"], "moveMinutes": 60, "capacity": 8, "locationId": "{North Warehouse}" } }
            //   """
            // Then each of the three shifts runs from 10:00 to 13:00 with People Needed 8 at "North Warehouse"
            // And their Role and Who Can See It are unchanged
            // And a "Shift changed" email (PW_Shift_Changed) is queued for Ana
            // And the answer has 3 ShiftViews with the new times, capacity 8, and locationName "North Warehouse"
        }
    );

    test.fixme(
        'Update shifts is refused: More people are already signed up than that. Raise the number or move people first @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
            // Given a coordinator
            // And a shift "Sat Sort" with People Needed 6 and 5 Confirmed Assignments
            // When the coordinator sets People Needed on "Sat Sort" to 4
            // Then the call is refused with "PW_Error_Shf_Capacity_Below_Filled"
            // And "Sat Sort" still has People Needed 6
        }
    );

    test.fixme(
        'Update shifts is refused when a new length would end a shift before it starts @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
            // Given a coordinator
            // And a shift "Sat Sort" from 9:00 to 12:00
            // When the coordinator sets the length of "Sat Sort" to -30 minutes
            // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
            // And "Sat Sort" still runs from 9:00 to 12:00
        }
    );

    test.fixme('Update shifts is refused for more than 200 shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.updateShifts @negative
        // Given a coordinator
        // And 201 shifts
        // When the coordinator moves all 201 shifts by 60 minutes in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no shift moves
    });

    test.fixme('Change 200 shifts in one call @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.updateShifts @bulk
        // Given a coordinator
        // And 200 shifts next month with People Needed 6, each with one Confirmed Assignment
        // When the coordinator sets People Needed to 10 on all 200 shifts in one call
        // Then each of the 200 shifts has People Needed 10
        // And the call stays within 4 SOQL queries, 2 DML statements, and 2500 ms of CPU
    });

    test.fixme('Copy shifts to new dates @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.copyShifts
        // Given a coordinator
        // And three "Sorter" shifts this week, Saturday 9:00 to 12:00, Sunday 9:00 to 12:00, and Monday 13:00 to 16:00, each with People Needed 6 and Confirmed Assignments
        // When the coordinator copies the three shifts 7 days ahead, 2 times
        //   """
        //   { "request": { "sourceShiftIds": ["{Sat}", "{Sun}", "{Mon}"], "offsetDays": 7, "copies": 2 } }
        //   """
        // Then 6 new Shifts exist: the same three, one week later and two weeks later, at the same local times
        // And each copy keeps Role, People Needed, Location, and Who Can See It, with Status "Open"
        // And no Assignment is copied
        // And the answer has 6 ShiftViews, each with filled 0
    });

    test.fixme('A copy that lands on a closed date is not made @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.copyShifts
        // Given a coordinator
        // And a "Sorter" shift this Saturday at "Main Warehouse"
        // And a Closed Date at "Main Warehouse" next Saturday
        // When the coordinator copies the shift 7 days ahead, 2 times
        // Then one new Shift exists, two Saturdays from now
        // And no Shift is made on the closed date
    });

    test.fixme('Copy shifts is refused when it would make too many shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.copyShifts @negative
        // Given a coordinator
        // And 200 shifts this week
        // When the coordinator copies all 200 shifts 7 days ahead, 52 times
        // Then the call is refused with "PW_Error_Shf_Too_Many_Shifts"
        // And no Shift is created
    });

    test.fixme('Copy shifts is refused for more than 200 source shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.copyShifts @negative
        // Given a coordinator
        // And 201 shifts this week
        // When the coordinator copies all 201 shifts 7 days ahead, once
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Shift is created
    });

    test.fixme('Copy 200 shifts in one call @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.copyShifts @bulk
        // Given a coordinator
        // And 200 shifts this week
        // When the coordinator copies all 200 shifts 7 days ahead, once
        // Then 200 new Shifts exist one week later
        // And the call stays within 3 SOQL queries, 1 DML statement, and 2500 ms of CPU
    });

    test.fixme(
        'Cancel shifts, tell everyone on them, and offer open shifts in the same role @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelShifts
            // Given a coordinator
            // And a "Sorter" shift "Sat Sort" this Saturday with Confirmed Assignments for "Ana Ruiz" and "Ben Cole"
            // And a Cancelled Assignment for "Cara Diaz" on "Sat Sort"
            // And an open "Sorter" shift "Sun Sort" this Sunday with 3 Open Spots
            // When the coordinator cancels "Sat Sort":
            //   """
            //   { "request": { "shiftIds": ["{Sat Sort}"], "reason": "The truck broke down.", "offerAlternatives": true } }
            //   """
            // Then "Sat Sort" has Status "Cancelled" and Cancel Reason "The truck broke down."
            //   """
            //   PW_Shift__c.PW_Status__c = Cancelled, PW_Shift__c.PW_Cancel_Reason__c
            //   """
            // And Ana's and Ben's Assignments have Status "Cancelled", Cancelled On now, and Cancel Reason "The truck broke down."
            //   """
            //   PW_Assignment__c.PW_Status__c, PW_Cancelled_On__c, PW_Cancel_Reason__c
            //   """
            // And a "Shift cancelled" email (PW_Shift_Cancelled) is queued for Ana and for Ben, each offering "Sun Sort"
            // And no email is queued for Cara
            // And the answer is a CancelOutcome with shiftsCancelled 1, eventsCancelled 0, peopleNotified 2, and attendeesNotified 0
        }
    );

    test.fixme('Cancel shifts without offering other shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelShifts
        // Given a coordinator
        // And a "Sorter" shift "Sat Sort" with a Confirmed Assignment for "Ana Ruiz"
        // And an open "Sorter" shift "Sun Sort"
        // When the coordinator cancels "Sat Sort" with reason "Snow" and offerAlternatives false
        // Then a "Shift cancelled" email (PW_Shift_Cancelled) is queued for Ana that offers no other shift
    });

    test.fixme('Cancel shifts is refused for more than 200 shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelShifts @negative
        // Given a coordinator
        // And 201 shifts
        // When the coordinator cancels all 201 shifts in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no shift is cancelled and no email is queued
    });

    test.fixme('Cancel 200 shifts in one call @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelShifts @bulk
        // Given a coordinator
        // And 200 shifts next week, each with one Confirmed Assignment
        // When the coordinator cancels all 200 shifts with reason "Building closed" in one call
        // Then each of the 200 shifts and its Assignment has Status "Cancelled"
        // And 200 "Shift cancelled" emails (PW_Shift_Cancelled) are queued
        // And the call stays within 6 SOQL queries, 3 DML statements, and 4000 ms of CPU
    });

    test.fixme(
        'Cancel every shift and event at a location for one day and notify everyone affected @card:SHF-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay
            // Given a coordinator
            // And at "Main Warehouse" this Saturday: two shifts with 3 Confirmed Assignments between them, and a Published event "Open House" with 2 Registered registrations
            // And at "North Warehouse" this Saturday: one shift with 1 Confirmed Assignment
            // And at "Main Warehouse" this Sunday: one shift with 1 Confirmed Assignment
            // When the coordinator closes "Main Warehouse" for this Saturday:
            //   """
            //   { "request": { "locationId": "{Main Warehouse}", "day": "<this Saturday>", "reason": "Ice storm" } }
            //   """
            // Then both Saturday shifts at "Main Warehouse" have Status "Cancelled" and Cancel Reason "Ice storm"
            // And their 3 Assignments have Status "Cancelled"
            // And the event "Open House" has Status "Cancelled"
            //   """
            //   PW_Event__c.PW_Status__c = Cancelled
            //   """
            // And their 2 Registrations have Status "Cancelled"
            // And a "Location closed" email (PW_Location_Closed) is queued for each of the 3 people and each of the 2 registrants
            // And the "North Warehouse" shift and the Sunday shift are unchanged
            // And the answer is a CancelOutcome with shiftsCancelled 2, eventsCancelled 1, peopleNotified 3, and attendeesNotified 2
        }
    );

    test.fixme('Closing a location that was deleted is refused @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @negative
        // Given a coordinator
        // And a location "Old Warehouse" that was deleted
        // When the coordinator closes "Old Warehouse" for this Saturday with reason "Ice storm"
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme('Closing a location for a day is refused without a reason @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @negative
        // Given a coordinator
        // And a location "Main Warehouse" with shifts this Saturday
        // When the coordinator closes "Main Warehouse" for this Saturday with an empty reason
        // Then the call is refused with "PW_Error_Validation"
        // And no shift is cancelled
    });

    test.fixme('Close a location for a day with 200 people on its shifts @card:SHF-003', { tag: '@api' }, async () => {
        // Tags: @card:SHF-003 @api @op:ShiftGeneration.cancelLocationDay @bulk
        // Given a coordinator
        // And at "Main Warehouse" this Saturday: 10 shifts with 200 Confirmed Assignments between them
        // When the coordinator closes "Main Warehouse" for this Saturday with reason "Ice storm"
        // Then all 10 shifts and all 200 Assignments have Status "Cancelled"
        // And 200 "Shift cancelled" emails (PW_Shift_Cancelled) are queued
        // And the call stays within 8 SOQL queries, 4 DML statements, and 6000 ms of CPU
    });
});
