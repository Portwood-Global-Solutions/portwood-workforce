// Regression script for HRS-015 (API, through the Apex REST resources): Hours rules: one place for Hours Status and the daily limit.
// Skeleton written by tools/generators/regression from the @card:HRS-015 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-015 Hours rules: one place for Hours Status and the daily limit', () => {
    test.fixme(
        'Hours logged past the daily limit count the shifts already on that day @card:HRS-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-015 @api @op:Hours.logHours @negative
            // Given a volunteer "Ana Ruiz" with a Completed Assignment of 8 hours yesterday
            // And a coordinator with the PW_Coordinator permission set group
            // And Portwood Settings has Most Hours in a Day 12, the default
            // When the coordinator logs 5 hours for Ana on yesterday's date
            // Then the call is refused with "PW_Error_Hrs_Hours_Too_High"
            // And no Time Entry is created
            // And logging 4 hours for Ana on yesterday's date works
        }
    );
});
