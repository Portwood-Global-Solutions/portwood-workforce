// Regression script for SHF-011 (UI, through the screens): Close a location for a day.
// Skeleton written by tools/generators/regression from the @card:SHF-011 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-011 Close a location for a day', () => {
    test.fixme('Closing a location for a day cancels its shifts @card:SHF-011', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-011 @api @ui @op:ShiftGeneration.listLocations @op:ShiftGeneration.cancelLocationDay
        // Given at "Main Warehouse" this Saturday: two shifts with 3 Confirmed Assignments between them
        // And a coordinator has the Console open on the Calendar on this week
        // When the coordinator clicks Close for a day, picks "Main Warehouse" and this Saturday, types "Ice storm", and confirms
        // Then the screen says 2 shifts were cancelled and 3 people were told
        // And both shifts show as Cancelled on the Calendar
        // And a "Location closed" email (PW_Location_Closed) is queued for each of the 3 people
    });

    test.fixme('Closing a day with no reason is caught in the box @card:SHF-011', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-011 @api @ui @op:ShiftGeneration.cancelLocationDay @negative
        // Given a coordinator has the Console open on the Calendar on this week
        // When the coordinator clicks Close for a day, picks "Main Warehouse" and this Saturday, leaves the reason empty, and confirms
        // Then the box shows the message for "PW_Error_Validation" next to the reason
        // And no shift is cancelled
    });

    test.fixme('Closing a location someone deleted says so @card:SHF-011', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-011 @api @ui @op:ShiftGeneration.cancelLocationDay @negative
        // Given a coordinator has the Close for a day box open with "Old Warehouse" picked
        // And another coordinator deletes "Old Warehouse"
        // When the coordinator confirms
        // Then the box shows the message for "PW_Error_Not_Found"
    });

    test.fixme('Close for a day works with the keyboard alone @card:SHF-011', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-011 @ui @a11y
        // Given a coordinator has the Console open on the Calendar
        // When the coordinator closes a location for a day using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And every button has words and an icon
        // And axe finds no WCAG 2.1 AA violations
    });
});
