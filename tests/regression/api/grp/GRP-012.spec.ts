// Regression script for GRP-012 (API, through the Apex REST resources): Groups service: a group hours roll-up the group list reads.
// Skeleton written by tools/generators/regression from the @card:GRP-012 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-012 Groups service: a group hours roll-up the group list reads', () => {
    test.fixme("Each night, add up each group's hours from its members @card:GRP-012", { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system
        // Given a group "Acme Team" whose members have Hours This Year 10, 5.5, and blank
        // And a group "Book Club" with no members
        // When the nightly PW_GroupHoursRollupJob runs after the Contact hours roll-up
        // Then "Acme Team" has Hours This Year 15.5 and "Book Club" has 0
        // And the answer counts only the groups whose Hours This Year changed
    });

    test.fixme(
        "The group list reads each group's hours without reading its members @card:GRP-012",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-012 @api @op:Groups.listGroups @bulk
            // Given a coordinator
            // And 200 active groups with 25 members each, with Hours This Year added up
            // When the coordinator lists groups sorted by Name
            // Then each group's hoursThisYear is its Hours This Year
            // And the call reads no Group Member rows and stays within 2 SOQL queries and 2001 rows
        }
    );

    test.fixme('Add up hours for 200 groups in one call @card:GRP-012', { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @bulk
        // Given 200 groups made by the factory with 5 members each
        // When the group roll-up runs for all 200
        // Then every group's Hours This Year is the sum of its members' Hours This Year
        // And the call stays within 2 SOQL queries, 1 DML statement, and 2000 ms of CPU
    });

    test.fixme('The group roll-up refuses more than 200 groups @card:GRP-012', { tag: '@api' }, async () => {
        // Tags: @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @negative
        // When the group roll-up runs for 201 group Ids
        // Then the call is refused with "PW_Error_Too_Many"
        // And no group changes
    });
});
