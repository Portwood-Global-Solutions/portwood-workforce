// Regression script for INS-001 (API, through the Apex REST resources): Insights service: home.
// Skeleton written by tools/generators/regression from the @card:INS-001 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-001 Insights service: home', () => {
    test.fixme('What needs doing today, each with the wizard that does it @card:INS-001', { tag: '@api' }, async () => {
        // Tags: @card:INS-001 @api @op:Hours.listHoursForApproval @op:Insights.getHomeTodos @op:Intake.listReviewQueue @op:Swaps.listSwapsForApproval
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 3 Applications with Status "Submitted"
        // And 4 Assignments with Status "Completed" and Hours Status "Pending"
        // And a Shift "Monday Sort" that starts tomorrow with People Needed 10 and 2 Assignments with Status "Confirmed"
        // And 2 Shift Swaps with Status "Claimed"
        // And 1 Incident with Status "Open"
        // When "Casey Coordinator" calls Insights.getHomeTodos
        // Then the call succeeds and returns these HomeTodos, highest priority first:
        //   | kind                 | count |
        //   | ApplicationsToReview | 3     |
        //   | HoursToApprove       | 4     |
        //   | SwapsToApprove       | 2     |
        //   | ShiftsShort          | 1     |
        //   | IncidentsOpen        | 1     |
        // And every HomeTodo has a labelKey and a route that starts with "#/"
        // And the HoursToApprove count equals the number of rows Hours.listHoursForApproval returns for "Casey Coordinator"
        // And the ApplicationsToReview count equals the number of rows Intake.listReviewQueue returns for "Casey Coordinator"
        // And the SwapsToApprove count equals the number of rows Swaps.listSwapsForApproval returns for "Casey Coordinator"
        // And no ChecksToReview line is returned, because "Casey Coordinator" cannot read Background Checks
    });

    test.fixme('Home to-dos leave out kinds with nothing to do @card:INS-001', { tag: '@api' }, async () => {
        // Tags: @card:INS-001 @api @op:Insights.getHomeTodos
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And no Application, Time Entry, Shift Swap, or Incident is waiting
        // When "Casey Coordinator" calls Insights.getHomeTodos
        // Then the call succeeds and returns an empty list
    });

    test.fixme('Home to-dos run in user mode @card:INS-001', { tag: '@api' }, async () => {
        // Tags: @card:INS-001 @api @op:Insights.getHomeTodos @negative @security
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And 3 Applications with Status "Submitted"
        // When "Una Unlisted" calls Insights.getHomeTodos
        // Then the call returns no HomeTodo with a count above 0, or is refused
    });

    test.fixme(
        'Home to-dos stay within budget with 200 waiting records of each kind @card:INS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-001 @api @op:Insights.getHomeTodos @bulk
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 200 Applications with Status "Submitted"
            // And 200 Assignments with Status "Completed" and Hours Status "Pending"
            // And 200 Shifts starting in the next 3 days that each need more people
            // When "Casey Coordinator" calls Insights.getHomeTodos
            // Then the call uses at most 9 SOQL queries, 0 DML statements, and 2000 ms of CPU
            // And the ApplicationsToReview count is 200
        }
    );
});
