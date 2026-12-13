// Regression script for IMP-008 (API, through the Apex REST resources): Impact service: report hours through the hours service.
// Skeleton written by tools/generators/regression from the @card:IMP-008 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-008 Impact service: report hours through the hours service', () => {
    test.fixme(
        'The impact report counts shift hours and logged hours the same way as the hours screens @card:IMP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-008 @api @op:Impact.getImpactReport @op:Hours.sumHours
            // Given Portwood Settings has Value of an Hour 34.79
            // And a Program "Food Pantry" where "Ana Ruiz" has a Completed Assignment with 3.00 Approved hours and an Approved Time Entry of 2.00 hours, both dated last month
            // And a coordinator
            // When the coordinator asks for the impact report for last month and "Food Pantry"
            // Then the report's hours are 5.00 and its valueOfTime is 173.95, the same as Hours.getHoursTotals answers for Ana for last month
        }
    );
});
