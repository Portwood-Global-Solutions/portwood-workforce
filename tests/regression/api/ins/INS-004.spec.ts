// Regression script for INS-004 (API, through the Apex REST resources): Start your day on the Console home page.
// Skeleton written by tools/generators/regression from the @card:INS-004 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-004 Start your day on the Console home page', () => {
    test.fixme('Home shows counts that match each queue @card:INS-004', { tag: '@api' }, async () => {
        // Tags: @card:INS-004 @api @ui @op:Insights.getHomeTodos
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 3 Applications with Status "Submitted"
        // And 4 Assignments with Status "Completed" and Hours Status "Pending"
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/"
        // Then the home list shows "Applications to review" with 3 and "Hours to approve" with 4
        // And each count equals the count on the screen it links to
    });
});
