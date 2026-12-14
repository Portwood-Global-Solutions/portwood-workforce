// Regression script for PLT-007 (API, through the Apex REST resources): Every shift gets a check-in code.
// Skeleton written by tools/generators/regression from the @card:PLT-007 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-007 Every shift gets a check-in code', () => {
    test.fixme('Every new shift gets a check-in code @card:PLT-007', { tag: '@api' }, async () => {
        // Tags: @card:PLT-007 @api
        // Given a Program "Food Bank" with a Role "Sorter" and a published weekly schedule
        // When the nightly PW_ShiftGenerationJob makes 12 shifts, and a coordinator adds one shift with Check-In Code "SORT-7Q2X"
        //   """
        //   Shift = PW_Shift__c (PW_Check_In_Ref__c)
        //   """
        // Then each of the 12 generated shifts has an 8-character Check-In Code, all different, with no 0, O, 1, I, or L
        // And the coordinator's shift keeps "SORT-7Q2X"
    });
});
