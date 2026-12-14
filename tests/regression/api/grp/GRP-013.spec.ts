// Regression script for GRP-013 (API, through the Apex REST resources): Groups service: save a group without a leader.
// Skeleton written by tools/generators/regression from the @card:GRP-013 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-013 Groups service: save a group without a leader', () => {
    test.fixme('Save a group without a leader @card:GRP-013', { tag: '@api' }, async () => {
        // Tags: @card:GRP-013 @api @op:Groups.saveGroup
        // Given a coordinator
        // And an adult volunteer "Maria Rivera"
        // When the coordinator saves a group named "Book Club" of kind "Community Group" with no leader
        //   """
        //   draft = { name: "Book Club", kind: "Community Group" }
        //   """
        // Then a Volunteer Group "Book Club" exists with a blank Leader and no Group Member records
        // And the answer has a blank leaderName and memberCount 0
        // And saving "Book Club" again with Maria as the leader adds her as a Group Member with Member Type "Leader"
    });
});
