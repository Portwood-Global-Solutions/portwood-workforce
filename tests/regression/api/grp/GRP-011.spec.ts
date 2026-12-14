// Regression script for GRP-011 (API, through the Apex REST resources): Groups service: list groups and open one.
// Skeleton written by tools/generators/regression from the @card:GRP-011 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-011 Groups service: list groups and open one', () => {
    test.fixme('Staff list groups with their member counts @card:GRP-011', { tag: '@api' }, async () => {
        // Tags: @card:GRP-011 @api @op:Groups.listGroups
        // Given a coordinator
        // And groups "Rivera Family" with 4 members, "Acme Team" with 12 members, and "Book Club" with no leader and 2 members
        // When the coordinator lists groups sorted by Largest
        // Then the answer has "Acme Team" (12), "Rivera Family" (4), then "Book Club" (2)
        // And "Book Club" has a blank leader name
    });

    test.fixme('Staff open a group with its members @card:GRP-011', { tag: '@api' }, async () => {
        // Tags: @card:GRP-011 @api @op:Groups.getGroup
        // Given a coordinator
        // And a group "Rivera Family" led by "Maria Rivera", with members "Leo Rivera" (a minor whose waiver is current) and "Ana Rivera" (no waiver)
        // When the coordinator opens "Rivera Family"
        // Then the answer has details for "Rivera Family" with memberCount 3
        // And the members are Maria (Leader), Leo (Minor, waiverCurrent true), and Ana (Member, waiverCurrent false)
    });

    test.fixme('Opening a group that is gone answers Not Found @card:GRP-011', { tag: '@api' }, async () => {
        // Tags: @card:GRP-011 @api @op:Groups.getGroup @negative
        // Given a coordinator
        // And a group "Old Team" that was deleted
        // When the coordinator opens "Old Team" by its Id
        // Then the call is refused with "PW_Error_Not_Found" and status 404
    });

    test.fixme('List 200 groups in one call @card:GRP-011', { tag: '@api' }, async () => {
        // Tags: @card:GRP-011 @api @op:Groups.listGroups @bulk
        // Given a coordinator
        // And 200 active groups made by the factory
        // When the coordinator lists groups sorted by Name
        // Then the answer has 200 groups in name order
        // And the call stays within 2 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });
});
