// Regression script for HRS-004 (UI, through the screens): Check people in on the day.
// Skeleton written by tools/generators/regression from the @card:HRS-004 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-004 Check people in on the day', () => {
    test.fixme('Staff check in three people and close out the shift @card:HRS-004', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-004 @api @ui @op:ShiftGeneration.listCalendar @op:Assignment.listShiftRoster @op:Hours.applyRosterActions @op:Hours.closeOutShift
        // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
        // And Confirmed Assignments on the shift for "Ana Ruiz", "Ben Cole", and "Dee Shah"
        // And a coordinator with the PW_Coordinator permission set group opens Today in the Console
        // When the coordinator picks the shift from today's list, clicks Check in next to each of the three people, and later clicks Close out shift and finishes the wizard
        // Then the roster shows all three as checked in, then completed
        // And each of the three Assignments has Status "Completed" and Hours 3.00
        // And the Shift has Status "Completed"
        // And the close-out summary shows 3 completed, 0 no-shows, 9.00 hours recorded, and 3 thank-yous queued
    });

    test.fixme('A walk-in is matched to an existing Contact by email @card:HRS-004', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-004 @api @ui @op:Hours.addWalkIn
        // Given a Shift "Saturday Food Sort" today
        // And a Contact "Rosa Diaz" with email "rosa.diaz@example.org"
        // And a coordinator has Today open on that shift
        // When the coordinator clicks Add walk-in and enters "Rosa", "Diaz", and "rosa.diaz@example.org"
        // Then the screen says Rosa was found as an existing person
        // And Rosa shows on the roster as checked in
        // And there is still only one Contact with email "rosa.diaz@example.org"
    });

    test.fixme('A shift that is not today cannot be closed out @card:HRS-004', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-004 @api @ui @op:Hours.closeOutShift @negative
        // Given a Shift "Sunday Pantry" tomorrow with Confirmed Assignments
        // And a coordinator has Today open
        // When the coordinator opens the Sunday Pantry shift and tries to close it out
        // Then the step shows the message for "PW_Error_Hrs_Shift_Not_Today" in plain words
        // And the Shift's Status does not change
    });

    test.fixme('Today works by keyboard alone @card:HRS-004', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-004 @ui @a11y
        // Given a coordinator has Today open on a shift with 3 Confirmed Assignments
        // When the coordinator checks in a person and opens Close out shift using only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
