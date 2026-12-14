// Regression script for PLT-010 (API, through the Apex REST resources): Shift check-in codes: no query on insert.
// Skeleton written by tools/generators/regression from the @card:PLT-010 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-010 Shift check-in codes: no query on insert', () => {
    test.fixme("A new shift's check-in code costs no query @card:PLT-010", { tag: '@api' }, async () => {
        // Tags: @card:PLT-010 @api
        // Given a Program "Food Bank" with a Role "Sorter"
        // When a coordinator saves 200 shifts at once with no Check-In Code
        //   """
        //   Shift = PW_Shift__c (PW_Check_In_Ref__c)
        //   """
        // Then each shift has a 12-character Check-In Code, all different, with no 0, O, 1, I, or L
        // And the Shift trigger ran no SOQL query
    });

    test.fixme(
        'A check-in code already in use fails the save, with no retry @card:PLT-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-010 @api @negative
            // Given a Shift with Check-In Code "SORT7Q2XMN4K"
            // When a coordinator saves another shift with Check-In Code "SORT7Q2XMN4K"
            // Then the save fails with DUPLICATE_VALUE on the Check-In Code
            // And no shift is saved and no other code is drawn
        }
    );
});
