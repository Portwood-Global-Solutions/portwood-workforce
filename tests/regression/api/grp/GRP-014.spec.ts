// Regression script for GRP-014 (API, through the Apex REST resources): Groups service: take members out of a group.
// Skeleton written by tools/generators/regression from the @card:GRP-014 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-014 Groups service: take members out of a group', () => {
    test.fixme('Staff take members out of a group from its record @card:GRP-014', { tag: '@api' }, async () => {
        // Tags: @card:GRP-014 @api @op:Groups.removeMembers
        // Given a coordinator
        // And a group "Acme Team" led by "Pat Morgan", with members "Ana Ruiz" and "Ben Cole"
        // When the coordinator takes Ana and Pat out of the group
        // Then each gets a successful result and their Group Member records are gone
        // And their Contacts stay
        // And "Acme Team" has a blank Leader, and Ben is still a member
    });

    test.fixme(
        'Taking out the last adult of a group with a minor is refused for that member @card:GRP-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-014 @api @op:Groups.removeMembers @negative
            // Given a coordinator
            // And a group "Rivera Family" whose only members are "Maria Rivera" (Leader) and "Leo Rivera" (Minor)
            // When the coordinator takes Maria out of the group
            // Then Maria's result is refused with "PW_Error_Grp_Minor_Needs_Guardian"
            // And Maria is still a member
        }
    );

    test.fixme('Take 200 members out of groups in one call @card:GRP-014', { tag: '@api' }, async () => {
        // Tags: @card:GRP-014 @api @op:Groups.removeMembers @bulk
        // Given a coordinator
        // And 200 Group Members made by the factory, none of them a group's last adult with a minor
        // When the coordinator takes all 200 out
        // Then there are 200 successful results
        // And the call stays within 2 SOQL queries, 2 DML statements, and 1000 ms of CPU
    });
});
