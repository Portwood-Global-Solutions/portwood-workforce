// Regression script for CON-001 (API, through the Apex REST resources): Find your way around the Console.
// Skeleton written by tools/generators/regression from the @card:CON-001 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-001 Find your way around the Console', () => {
    test.fixme('Home shows what needs doing today @card:CON-001', { tag: '@api' }, async () => {
        // Tags: @card:CON-001 @api @ui @op:Insights.getHomeTodos
        // Given 3 Submitted Applications, 4 Pending Time Entries, and a Shift tomorrow with 2 Open Spots
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens Home in the Console
        // Then Home lists a to-do for each kind with its count, in priority order
        // And each to-do's blue button goes to the route the answer gives
        // And the call stays within 9 SOQL queries and 0 DML statements
    });

    test.fixme(
        'Home to-dos show nothing to a user without a Portwood permission set @card:CON-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CON-001 @api @op:Insights.getHomeTodos @negative @security
            // Given 3 Submitted Applications and 4 Pending Time Entries
            // And a user with no Portwood permission set
            // When that user asks for the Home to-dos
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no to-do count is sent
        }
    );
});
