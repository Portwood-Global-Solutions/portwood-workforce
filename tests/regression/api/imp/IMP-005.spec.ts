// Regression script for IMP-005 (API, through the Apex REST resources): Report on outcomes.
// Skeleton written by tools/generators/regression from the @card:IMP-005 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-005 Report on outcomes', () => {
    test.fixme('Meals served by month shows @card:IMP-005', { tag: '@api' }, async () => {
        // Tags: @card:IMP-005 @api @ui
        // Given a coordinator
        // And an Impact Metric "Meals Served" with entries of 100 in January, 150 in February, and 200 in March of this year
        // When the coordinator opens the Impact dashboard and clicks the Meals Served by month chart
        // Then the Impact Entries by Metric and Month report (PW_Impact_By_Metric_And_Month) opens in the PW_Impact_Reports folder
        // And it shows "Meals Served" with 100 for January, 150 for February, and 200 for March
    });

    test.fixme('Totals match the impact report screen @card:IMP-005', { tag: '@api' }, async () => {
        // Tags: @card:IMP-005 @api @ui @op:Impact.getImpactReport
        // Given a coordinator
        // And a Program "Food Pantry" with an Impact Metric "Meals Served" and 1,000 meals logged last month
        // When the coordinator runs the Impact Entries by Metric and Month report for last month
        // Then its "Meals Served" total for "Food Pantry" is 1,000
        // And it equals the "Meals Served" row value getImpactReport answers for last month and "Food Pantry"
        // And the dashboard component shows the same number its source report shows
    });

    test.fixme('A retired metric still shows its past entries @card:IMP-005', { tag: '@api' }, async () => {
        // Tags: @card:IMP-005 @api @ui
        // Given a coordinator
        // And a retired Impact Metric "Pounds Sorted" (Active false) with entries of 300 last month
        // When the coordinator runs the Impact Entries by Metric and Month report for last month
        // Then it shows "Pounds Sorted" with 300
    });

    test.fixme('The impact reports run with 2,000 entries @card:IMP-005', { tag: '@api' }, async () => {
        // Tags: @card:IMP-005 @api @bulk
        // Given the regression org is seeded with 2,000 Impact Entries across 4 metrics and 12 months
        // When each report in the PW_Impact_Reports folder runs
        // Then each finishes inside the standard report limits with totals that add up to the seeded amounts
    });

    test.fixme(
        'A user without a Portwood permission set cannot open the impact reports @card:IMP-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-005 @api @ui @negative @security
            // Given a user with no Portwood permission set
            // When that user looks for the PW_Impact_Reports and PW_Impact_Dashboards folders
            // Then neither folder is shown to them
            // And no impact report uses a field a Portwood permission set hides from coordinators
        }
    );
});
