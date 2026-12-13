// Regression script for PLC-002 (UI, through the screens): Place someone in an ongoing role.
// Skeleton written by tools/generators/regression from the @card:PLC-002 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLC-002 Place someone in an ongoing role', () => {
    test.fixme('A coordinator places a mentor for six months @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @api @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/placements", starts a new placement, picks "Ava Reed", Role "Mentor", supervisor "Morgan Supervisor", schedule "Tuesdays 4 to 6 pm", a start of today and an end 6 months from today, and clicks the blue button on the review step
        // Then the placements list shows "Ava Reed" in "Mentor" ending 6 months from today
        // And one Placement is saved for "Ava Reed" in Role "Mentor" with End Date 6 months from today
    });

    test.fixme('Ending a placement asks for a reason @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @api @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @negative
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens "P-1" at "#/placements", clicks End placement, and tries to go on without a reason
        // Then the step shows that a reason is needed and the blue button does not end the placement
        // And Placement "P-1" still has Status "Active"
    });

    test.fixme('Placements ending soon are flagged @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement for "Ava Reed" in Role "Mentor" with Status "Active" and End Date 20 days from today
        // And a Placement for "Ben Ortiz" in Role "Mentor" with Status "Active" and End Date 90 days from today
        // When "Casey Coordinator" opens the Console at "#/placements"
        // Then the row for "Ava Reed" is flagged as ending soon, in words and with an icon
        // And the row for "Ben Ortiz" is not flagged
    });

    test.fixme('The placements screen shows refusals in plain words @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.savePlacement @negative
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And "Casey Coordinator" is signed in to the Console
        // And these cases, each tried on its own:
        //   | operation      | labelKey             | action                                  | message                                                       |
        //   | savePlacement  | PW_Error_Validation  | finishes the new placement wizard       | Something needs a fix. Check the answers marked in red.       |
        //   | savePlacement  | PW_Error_Plc_Overlap | finishes the new placement wizard       | This person already has this commitment on those dates.   |
        //   | endPlacement   | PW_Error_Not_Found   | ends a placement with a reason          | We couldn't find that. It may have been removed.              |
        // And Placements.the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" the case's action on "#/placements"
        // Then the step shows the case's message
    });

    test.fixme('The placements list stays usable with 200 placements @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @bulk @a11y
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And listPlacements returns 200 PlacementViews
        // When "Casey Coordinator" opens the Console at "#/placements"
        // Then the list is paged, sortable by end date, and every row is reachable by keyboard
    });

    test.fixme('The placements screen works by keyboard only @card:PLC-002', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-002 @ui @op:Placements.endPlacement @op:Placements.listPlacements @op:Placements.savePlacement @a11y
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // When "Casey Coordinator" opens the Console at "#/placements" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
