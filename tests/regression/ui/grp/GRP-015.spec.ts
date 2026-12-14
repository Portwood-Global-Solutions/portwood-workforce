// Regression script for GRP-015 (UI, through the screens): Take members out from a group record.
// Skeleton written by tools/generators/regression from the @card:GRP-015 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-015 Take members out from a group record', () => {
    test.fixme('A coordinator takes a member out from the group record @card:GRP-015', { tag: '@ui' }, async () => {
        // Cannot be driven yet: no record page in force-app or the org places c-pw-group-members (the card's PW_Volunteer_Group_Record_Page flexipage is missing).
        // Tags: @card:GRP-015 @ui @op:Groups.removeMembers
        // Given a coordinator
        // And a Volunteer Group record "Acme Team" with members "Ana Ruiz" and "Ben Cole"
        // When the coordinator opens the group record, clicks Take out beside Ana, and confirms
        // Then the group members card lists Ben only
        // And Ana's person record still exists
    });
});
