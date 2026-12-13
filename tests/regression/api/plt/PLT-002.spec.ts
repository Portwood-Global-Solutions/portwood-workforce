// Regression script for PLT-002 (API, through the Apex REST resources): Staff can check in and edit records in their own chapter.
// Skeleton written by tools/generators/regression from the @card:PLT-002 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-002 Staff can check in and edit records in their own chapter', () => {
    test.fixme(
        'A coordinator checks people in on a shift in their chapter that someone else made @card:PLT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-002 @api @security
            // Given chapters "North" and "South" with Chapters on, and coordinators "Kim" and "Lee" who work in "North"
            // And "Kim" owns the program "North Pantry" in "North" with a shift today and a Confirmed Assignment for "Ana Ruiz"
            // When "Lee" checks Ana in
            // Then Ana's Assignment has Status "Checked In"
            // And "Kim" still owns "North Pantry"
        }
    );

    test.fixme(
        'A coordinator changes a program in their chapter that another coordinator made @card:PLT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-002 @api @security
            // Given coordinators "Kim" and "Lee" who work in chapter "North"
            // And "Kim" owns the program "North Pantry" in "North" with the Role "Sorter" and 3 upcoming shifts
            // When "Lee" renames "North Pantry" to "North Food Pantry" and sets one shift to 8 People Needed
            // Then both changes are saved
            // And when "Lee" tries the same on a "South" program owned by someone else, nothing is saved, though "Lee" can still read it
        }
    );

    test.fixme('With Chapters off, coordinators change every program @card:PLT-002', { tag: '@api' }, async () => {
        // Tags: @card:PLT-002 @api @security
        // Given Chapters is off and coordinators "Kim" and "Lee"
        // And "Kim" owns the program "Food Rescue" with a shift today and a Confirmed Assignment for "Ana Ruiz"
        // When "Lee" checks Ana in and renames "Food Rescue"
        // Then both changes are saved
        // And an admin can change any program, in any chapter or none
    });

    test.fixme('A coordinator links a requirement an admin made @card:PLT-002', { tag: '@api' }, async () => {
        // Tags: @card:PLT-002 @api @security
        // Given an admin made the Requirement "General waiver"
        //   """
        //   PW_Requirement__c (Name, PW_Requirement_Type__c)
        //   """
        // And a coordinator owns the program "Food Rescue" with the Role "Sorter"
        // When the coordinator adds "General waiver" to "Sorter"
        // Then a Role Requirement links "Sorter" to "General waiver"
        // And the coordinator still cannot edit "General waiver" itself
    });

    test.fixme(
        "A chapter coordinator still changes only their own chapter's programs @card:PLT-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-002 @api @security @negative
            // Given chapters "North" and "South" with Chapters on, and a Chapter Coordinator "Nia" for "North"
            // And the programs "North Pantry" in "North" and "South Pantry" in "South", each owned by a coordinator
            // When "Nia" lists programs and tries to change "South Pantry" and one of its shifts
            // Then "Nia" sees "North Pantry" and not "South Pantry"
            // And neither change is saved
        }
    );
});
