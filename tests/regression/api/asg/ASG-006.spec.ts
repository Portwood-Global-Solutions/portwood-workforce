// Regression script for ASG-006 (API, through the Apex REST resources): Fill a shift from its record page.
// Skeleton written by tools/generators/regression from the @card:ASG-006 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-006 Fill a shift from its record page', () => {
    test.fixme('A coordinator adds a person from the Shift page @card:ASG-006', { tag: '@api' }, async () => {
        // Tags: @card:ASG-006 @api @ui @op:Assignment.assignPeople @op:Assignment.listShiftRoster
        // Given a Shift "Saturday Food Sort" tomorrow with 5 People Needed and 2 Confirmed Assignments
        // And an eligible volunteer "Ana Ruiz"
        // And a coordinator has the Shift record page open with the roster card
        // When the coordinator picks Ana in Quick add and presses Add
        // Then the roster card lists Ana with Status "Confirmed"
        // And Ana has an Assignment on the shift with Status "Confirmed"
    });

    test.fixme('The roster shows spots left @card:ASG-006', { tag: '@api' }, async () => {
        // Tags: @card:ASG-006 @api @ui @op:Assignment.listShiftRoster
        // Given a Shift "Saturday Food Sort" tomorrow with 5 People Needed, 3 Confirmed Assignments, and 1 Cancelled Assignment
        // When a coordinator opens the Shift record page
        // Then the roster card says 2 spots left
        // And it lists the 3 Confirmed people
    });

    test.fixme('Cancel removes a person and opens the spot @card:ASG-006', { tag: '@api' }, async () => {
        // Tags: @card:ASG-006 @api @ui @op:Assignment.cancelAssignments @op:Assignment.listShiftRoster
        // Given a full Shift "Saturday Food Sort" tomorrow with 2 People Needed and Confirmed Assignments for "Ana Ruiz" and "Ben Cole"
        // And a coordinator has the Shift record page open with the roster card
        // When the coordinator presses Cancel on Ana's line and confirms
        // Then Ana's Assignment has Status "Cancelled"
        // And the roster card no longer lists Ana and says 1 spot left
    });
});
