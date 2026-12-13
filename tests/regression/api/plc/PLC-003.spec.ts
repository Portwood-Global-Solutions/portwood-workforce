// Regression script for PLC-003 (API, through the Apex REST resources): Log hours for your ongoing role.
// Skeleton written by tools/generators/regression from the @card:PLC-003 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLC-003 Log hours for your ongoing role', () => {
    test.fixme('A mentor logs three hours @card:PLC-003', { tag: '@api' }, async () => {
        // Tags: @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/my-commitments", picks "Mentor", enters 3 hours for yesterday with "Homework help", and clicks the blue button
        // Then the page thanks "Ava Reed" and shows the 3 hours as waiting for approval
        // And one Time Entry is saved for "Ava Reed" against Placement "P-1" with Hours 3 and Status "Pending"
    });

    test.fixme('An ended placement cannot take new hours @card:PLC-003', { tag: '@api' }, async () => {
        // Tags: @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/my-commitments"
        // Then "Mentor" shows as ended with no way to log hours
        // And no Time Entry is saved
    });

    test.fixme('Hours show under My hours as pending @card:PLC-003', { tag: '@api' }, async () => {
        // Tags: @card:PLC-003 @api @ui @op:Placements.listMyCommitments @op:Placements.logMyPlacementHours @guest
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
        // And "Ava Reed" logged 3 hours for yesterday against "P-1" on "#/my-commitments"
        // When "Ava Reed" opens My hours in the portal
        // Then a line for 3 hours on yesterday shows with status "Pending"
    });
});
