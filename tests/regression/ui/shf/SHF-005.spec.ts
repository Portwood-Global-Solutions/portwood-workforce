// Regression script for SHF-005 (UI, through the screens): Plan a recurring schedule.
// Skeleton written by tools/generators/regression from the @card:SHF-005 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-005 Plan a recurring schedule', () => {
    test.fixme(
        'A coordinator publishes a weekly schedule and sees its first shifts @card:SHF-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SHF-005 @api @ui @op:ShiftGeneration.listPrograms @op:ShiftGeneration.previewPattern @op:ShiftGeneration.publishPattern
            // Given an Active program "Food Rescue" with Role "Sorter" at "Main Warehouse"
            // And a coordinator has the Console open on New Schedule
            //   """
            //   {{org}}/lightning/n/PW_Console#/schedules/new
            //   """
            // When the coordinator picks "Food Rescue" and "Sorter", picks Saturday from 9:00 to 12:00 with 6 people for 8 weeks, and presses only the blue button through to Publish
            // Then the Role step offered only the roles of "Food Rescue", from the program list
            // And the Preview step listed the first eight Saturdays before Publish
            // And the review step read back "Every Saturday, 9 a.m. to noon, 6 people each" before Publish
            // And a Shift Pattern for "Sorter" exists with Weeks Ahead 8
            // And 8 Open Shifts exist for "Sorter" on the next 8 Saturdays
            // And the screen shows the first shifts, with a link to the calendar
        }
    );

    test.fixme('A schedule made for an event puts its shifts on the event @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @api @ui @op:EventRegistration.listEvents @op:ShiftGeneration.publishPattern
        // Given an Active program "Food Rescue" with Role "Sorter"
        // And a Published Event "Spring Food Drive" on the next two Saturdays
        // And a coordinator has the Console open on New Schedule
        // When the coordinator picks "Food Rescue" and "Sorter", picks "Spring Food Drive" on the optional Which event step, picks Saturday from 9:00 to 12:00 with 6 people for 2 weeks, and publishes
        // Then the review step read back the event's name before Publish
        // And 2 Open Shifts exist for "Sorter", each with Event "Spring Food Drive"
        // And skipping the Which event step makes shifts with no event
    });

    test.fixme('Closed dates are skipped in the preview @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern
        // Given an Active program "Food Rescue" with Role "Sorter" at "Main Warehouse"
        // And a Closed Date at "Main Warehouse" on the third Saturday from next Saturday, with Reason "Holiday"
        // And a coordinator has the Console open on New Schedule
        // When the coordinator picks "Sorter", Saturday 9:00 to 12:00 for 4 weeks, and reaches the Preview step
        // Then the Preview lists 4 Saturdays
        // And the third one is marked as skipped, with the words "Holiday", not only a color
        // And after Publish no Shift exists on that Saturday
    });

    test.fixme('A schedule with no days cannot be published @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
        // Given an Active program "Food Rescue" with Role "Sorter"
        // And a coordinator has the Console open on New Schedule
        // When the coordinator picks "Sorter", picks no day, and presses the blue button on the When step
        // Then the step shows the message for "PW_Error_Shf_Bad_Rule"
        // And the wizard stays on the When step
        // And no Shift Pattern or Shift is saved
    });

    test.fixme(
        'A schedule that makes too many shifts says to pick fewer weeks @card:SHF-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
            // Given an Active program "Food Rescue" with Role "Sorter"
            // And a coordinator has the Console open on New Schedule
            // When the coordinator picks every day of the week for 104 weeks and reaches the Preview step
            // Then the step shows the message for "PW_Error_Shf_Too_Many_Shifts"
            // And no Shift Pattern or Shift is saved
        }
    );

    test.fixme('A schedule with no people needed is caught on the step @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @api @ui @op:ShiftGeneration.previewPattern @negative
        // Given an Active program "Food Rescue" with Role "Sorter"
        // And a coordinator has the Console open on New Schedule
        // When the coordinator sets the number of people to 0 and presses the blue button
        // Then the step shows the message for "PW_Error_Validation"
    });

    test.fixme('Stop on the schedule wizard keeps the answers @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @api @ui @op:Setup.saveWizardDraft
        // Given an Active program "Food Rescue" with Role "Sorter"
        // And a coordinator has the Console open on New Schedule with "Sorter" and Saturday 9:00 to 12:00 picked
        // When the coordinator presses the red Stop button
        // Then no Shift Pattern or Shift is saved
        // And a Wizard Draft is saved for the schedule wizard through Setup.saveWizardDraft
        // And Home lists the unfinished schedule
        // And opening it reopens the wizard with "Sorter" and Saturday 9:00 to 12:00 filled in
    });

    test.fixme('A preview of 200 shifts stays usable @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @ui @op:ShiftGeneration.previewPattern @bulk
        // Given an Active program "Food Rescue" with Role "Sorter"
        // And a coordinator has the Console open on New Schedule
        // When the coordinator picks Monday through Friday for 40 weeks and reaches the Preview step
        // Then the Preview shows the 200 shifts a page at a time, in date order
        // And the coordinator can reach every page with the keyboard alone
    });

    test.fixme('New Schedule works with the keyboard alone @card:SHF-005', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-005 @ui @a11y
        // Given a coordinator has the Console open on New Schedule
        // When the coordinator makes a weekly schedule using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And picked days are shown in words, not only by color
        // And axe finds no WCAG 2.1 AA violations on any step
    });
});
