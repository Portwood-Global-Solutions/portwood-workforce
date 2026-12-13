// Regression script for SHF-004 (UI, through the screens): Start a new program.
// Skeleton written by tools/generators/regression from the @card:SHF-004 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-004 Start a new program', () => {
    test.fixme('A coordinator publishes a program with one role @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram
        // Given a coordinator has the Console open on New Program
        //   """
        //   {{org}}/lightning/n/PW_Console#/programs/new
        //   """
        // And a location "Main Warehouse"
        // When the coordinator names the program "Food Rescue", picks "Main Warehouse", adds the role "Sorter", and presses only the blue button through to Publish
        // Then the review step read back the program name, the location, and the role "Sorter" before Publish
        // And a Program "Food Rescue" exists with Status "Active" and one Role "Sorter"
        // And the Programs list shows "Food Rescue" as Active
        // And the wizard shows what to do next as blue buttons, such as making a schedule
    });

    test.fixme('A program with no roles cannot be published @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram @negative
        // Given a coordinator has the Console open on New Program
        // When the coordinator names the program "Food Rescue", adds no role, and presses Publish on the review step
        // Then the step shows the message for "PW_Error_Shf_No_Roles"
        // And the wizard goes back to the Roles step
        // And no Active program "Food Rescue" exists
    });

    test.fixme('Stop keeps the program as a draft @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft
        // Given a coordinator has the Console open on New Program
        // And the coordinator named the program "Food Rescue" and added the role "Sorter"
        // When the coordinator presses the red Stop button
        // Then a Program "Food Rescue" exists with Status "Draft" and one Role "Sorter"
        // And the Programs list shows "Food Rescue" as Draft
        // And opening it again reopens the wizard with "Food Rescue" and "Sorter" filled in
        // And Back on each step is a plain link
    });

    test.fixme('A blank program name is caught on the step @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @api @ui @op:ShiftGeneration.saveProgramDraft @negative
        // Given a coordinator has the Console open on New Program
        // When the coordinator leaves the program name empty and presses the blue button
        // Then the step shows the message for "PW_Error_Validation" next to the name
        // And the wizard stays on the About this program step
    });

    test.fixme('Publishing a program someone deleted says so @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @api @ui @op:ShiftGeneration.publishProgram @negative
        // Given a coordinator has a Draft program "Food Rescue" open in the New Program wizard
        // And another coordinator deletes "Food Rescue"
        // When the coordinator presses Publish on the review step
        // Then the step shows the message for "PW_Error_Not_Found"
    });

    test.fixme('A list of 200 programs stays usable @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @ui @op:ShiftGeneration.listPrograms @bulk
        // Given a coordinator has the Console open on Programs
        // And the org has 200 programs
        // When the Programs list loads
        // Then it shows the programs a page at a time, sorted by name
        // And the coordinator can reach every page and every row with the keyboard alone
    });

    test.fixme('New Program works with the keyboard alone @card:SHF-004', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-004 @ui @a11y
        // Given a coordinator has the Console open on New Program
        // When the coordinator makes a program with one role using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And every button has words and an icon
        // And axe finds no WCAG 2.1 AA violations on any step
    });
});
