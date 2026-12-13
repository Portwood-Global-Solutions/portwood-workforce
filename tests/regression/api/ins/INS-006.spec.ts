// Regression script for INS-006 (API, through the Apex REST resources): Watch volunteer engagement on a dashboard.
// Skeleton written by tools/generators/regression from the @card:INS-006 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-006 Watch volunteer engagement on a dashboard', () => {
    test.fixme('Active volunteers by month comes from snapshots @card:INS-006', { tag: '@api' }, async () => {
        // Tags: @card:INS-006 @api @ui
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Metric Snapshots "Active People" with Period "Month" for each of the last 6 months with Values 30, 32, 35, 33, 40, and 41
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" runs the Portwood report of active volunteers by month
        // Then the report shows 6 months with the values 30, 32, 35, 33, 40, and 41
        // And the report's source is the Metric Snapshot report type
    });

    test.fixme('New versus lapsed shows by quarter @card:INS-006', { tag: '@api' }, async () => {
        // Tags: @card:INS-006 @api @ui
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Metric Snapshots "New People" and "Lapsed People" with Period "Month" for each month of the last 2 quarters
        // When "Casey Coordinator" runs the Portwood report of new versus lapsed volunteers
        // Then the report groups by quarter and shows the "New People" and "Lapsed People" totals side by side
        // And each quarter's totals equal the sum of its months' Metric Snapshot values
    });

    test.fixme('The dashboard runs as the viewing user @card:INS-006', { tag: '@api' }, async () => {
        // Tags: @card:INS-006 @api @ui
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Chapter "North" and a Chapter "South"
        // And Metric Snapshots "Active People" for both Chapters this month
        // And a staff user "Nora North" with the "Portwood Chapter Coordinator" permission set group who sees only Chapter "North"
        // When "Nora North" opens the Portwood Engagement dashboard
        // Then the dashboard runs as "Nora North" and shows only Chapter "North" numbers
        // And each dashboard component shows the same number as the report behind it
    });

    test.fixme(
        'Engagement reports run within report limits on 2,000 snapshots @card:INS-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-006 @api @bulk
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 2000 Metric Snapshots across every Metric value
            // When "Casey Coordinator" runs each Portwood engagement report
            // Then each report finishes inside the standard report limits with no error
            // And every report and dashboard name and folder name starts with "PW_" in its API name
        }
    );
});
