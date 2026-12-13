// Regression script for SHF-007 (API, through the Apex REST resources): Shift generation service: open shifts.
// Skeleton written by tools/generators/regression from the @card:SHF-007 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-007 Shift generation service: open shifts', () => {
    test.fixme("Open shifts for the portal's Sign Up for Shifts page @card:SHF-007", { tag: '@api' }, async () => {
        // Tags: @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest
        // Given an Active program "Food Rescue" with a Public Role "Sorter" at "Main Warehouse"
        // And "Sorter" has these shifts:
        //   | Shift      | Starts       | Status    | People Needed | Confirmed | Who Can See It  |
        //   | Sat Sort   | next Sat 9am | Open      | 6             | 2         | Same as Role    |
        //   | Sun Sort   | next Sun 9am | Open      | 6             | 0         | Public          |
        //   | Full Sort  | next Sat 1pm | Full      | 2             | 2         | Public          |
        //   | Gone Sort  | next Mon 9am | Cancelled | 6             | 0         | Public          |
        //   | Past Sort  | yesterday    | Open      | 6             | 1         | Public          |
        //   | Team Sort  | next Tue 9am | Open      | 6             | 0         | Volunteers Only |
        //   | Quiet Sort | next Wed 9am | Open      | 6             | 0         | Invite Only     |
        // And a Draft program "Garden Days" with a Public Role "Weeder" and an Open shift next Saturday
        // When a person with no session lists open shifts
        // Then the answer has 2 OpenShiftViews, "Sat Sort" then "Sun Sort", soonest first
        // And "Sat Sort" has roleName "Sorter", programName "Food Rescue", locationName "Main Warehouse", and spotsLeft 4
        // And no answer names a person booked on a shift or a shift lead
    });

    test.fixme(
        'A shift set to Same as Role follows its role, and its role follows the program @card:SHF-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @security
            // Given an Active program "Food Rescue" with Who Can See It "Volunteers Only"
            // And a Role "Sorter" in it with Who Can See It "Same as Program"
            // And an Open shift next Saturday for "Sorter" with Who Can See It "Same as Role"
            // When a person with no session lists open shifts
            // Then the answer has no OpenShiftViews
            // And after the program is set to "Public", the same call lists the shift
        }
    );

    test.fixme('Open shifts filtered by program, chapter, and dates @card:SHF-007', { tag: '@api' }, async () => {
        // Tags: @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest
        // Given Active programs "North Pantry" in chapter "North" and "South Pantry" in chapter "South", each with a Public Role and an Open shift next Saturday and in five weeks
        // When a person with no session lists open shifts for program "North Pantry" from today to two weeks ahead
        // Then the answer has 1 OpenShiftView, the "North Pantry" shift next Saturday
        // And listing for chapter "South" with no dates gives both "South Pantry" shifts, the next 60 days by default
    });

    test.fixme(
        'List open shifts is refused for a range that ends before it starts @card:SHF-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @negative
            // When a person with no session lists open shifts from next Monday to last Monday
            // Then the call is refused with "PW_Error_Validation"
            // And the answer gives the labelKey and plain words, and no stack trace or field names
        }
    );

    test.fixme(
        'Open shifts with 250 public shifts ahead stays within budget @card:SHF-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-007 @api @op:ShiftGeneration.listOpenShifts @guest @bulk
            // Given an Active program "Food Rescue" with a Public Role and 250 Open shifts over the next 60 days
            // When a person with no session lists open shifts
            // Then the answer has the first 200 OpenShiftViews, soonest first
            // And the call uses at most 2 SOQL queries and 1500 ms of CPU
        }
    );
});
