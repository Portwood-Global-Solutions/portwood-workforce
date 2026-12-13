// Regression script for WTL-002 (UI, through the screens): Work the waitlist.
// Skeleton written by tools/generators/regression from the @card:WTL-002 scenarios in
// score/acceptance/wtl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WTL-002 Work the waitlist', () => {
    test.fixme('A coordinator promotes the second person on the waitlist @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @op:Waitlist.promoteManually
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
        //   """
        //   {{org}}/lightning/n/PW_Console#/shifts/waitlist
        //   """
        // And the shift has 3 People Needed and 2 Confirmed Assignments
        // And Ana Ruiz is waitlisted at position 1 and Ben Cole at position 2
        // When the coordinator clicks Promote on Ben's row
        // Then Ben's row leaves the waitlist and the screen says Ben has the spot
        // And Ana is still first in line
        // And Ben's Assignment has Status "Confirmed"
    });

    test.fixme('A coordinator moves a person to the top @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @op:Waitlist.reorderWaitlist
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
        // And Ana Ruiz, Ben Cole, and Cara Diaz are waitlisted at positions 1, 2, and 3
        // When the coordinator moves Cara to the top with the arrow buttons
        // Then the list reads Cara, Ana, Ben
        // And Cara's Waitlist Position is 1, Ana's is 2, and Ben's is 3
        // And after a reload the list still reads Cara, Ana, Ben
    });

    test.fixme('A promoted person gets a confirmation @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.promoteManually
        // Given a coordinator has the Console open on the waitlist for a Shift "Saturday Food Sort" with 1 open spot
        // And Ana Ruiz is waitlisted at position 1 and allows email
        // When the coordinator clicks Promote on Ana's row
        // Then a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ana, related to her Assignment
        // And a PW_Assignment_Changed__e event is published for Ana's Assignment with New Status "Confirmed"
    });

    test.fixme('Promoting on a full shift says what to do @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.promoteManually @negative
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
        // And the shift has 2 People Needed and 2 Confirmed Assignments
        // And Ana Ruiz is waitlisted at position 1
        // When the coordinator clicks Promote on Ana's row
        // Then the screen shows the message for "PW_Error_Asg_Shift_Full"
        // And Ana is still first in line
    });

    test.fixme('A waitlist that changed while sorting asks for a reload @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.reorderWaitlist @negative
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
        // And Ana Ruiz and Ben Cole are waitlisted at positions 1 and 2
        // And Cara Diaz joins the waitlist after the screen loaded
        // When the coordinator moves Ben to the top
        // Then the screen shows the message for "PW_Error_Wtl_Order_Mismatch" with a Reload button
        // And no Waitlist Position changes
    });

    test.fixme('Promoting someone who already left the waitlist says so @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.promoteManually @negative
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
        // And Ana Ruiz is waitlisted at position 1
        // And Ana cancels her Assignment after the screen loaded
        // When the coordinator clicks Promote on Ana's row
        // Then the screen shows the message for "PW_Error_Wtl_Not_Waitlisted"
        // And Ana's Assignment stays "Cancelled"
    });

    test.fixme('The waitlist screen for a deleted shift says it is gone @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @negative
        // Given a coordinator opens the Console waitlist for a Shift that was deleted
        // When the screen loads
        // Then the screen shows the message for "PW_Error_Not_Found"
    });

    test.fixme('A waitlist of 200 people stays usable on the screen @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @ui @op:Waitlist.listWaitlist @bulk
        // Given a coordinator has the Console open on the waitlist for a full Shift "Big Day"
        // And 200 people are waitlisted on it
        // When the screen loads
        // Then the list shows the people a page at a time, in line order
        // And the coordinator can reach every page and every row with the keyboard alone
    });

    test.fixme('The waitlist screen works with the keyboard alone @card:WTL-002', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-002 @ui @a11y
        // Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort" with 3 people waiting
        // When the coordinator moves a person up and promotes a person using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And moving a person up is possible without dragging
        // And axe finds no WCAG 2.1 AA violations
    });
});
