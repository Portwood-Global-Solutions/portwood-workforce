// Regression script for WTL-003 (UI, through the screens): Work the waitlist from a shift record.
// Skeleton written by tools/generators/regression from the @card:WTL-003 scenarios in
// score/acceptance/wtl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WTL-003 Work the waitlist from a shift record', () => {
    test.fixme('The waitlist shows in order @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @api @ui @op:Waitlist.listWaitlist
        // Given a coordinator
        // And a full Shift "Saturday Food Sort" with Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3
        // When the coordinator opens the "Saturday Food Sort" Shift record
        //   """
        //   {{org}}/lightning/o/PW_Shift__c/list, then the record; component pwWaitlistCard
        //   """
        // Then the Waitlist card lists Ana, Ben, and Cara in that order, each with their position
    });

    test.fixme('Promote fills the spot @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @api @ui @op:Waitlist.promoteManually
        // Given a coordinator
        // And a Shift "Saturday Food Sort" with 3 People Needed, 2 Confirmed Assignments, and Ana Ruiz waitlisted at position 1
        // And the coordinator has the Shift record open
        // When the coordinator clicks Promote next to Ana on the Waitlist card
        // Then Ana leaves the Waitlist card
        // And the shift shows 0 Open Spots
        // And Ana's Assignment has Status "Confirmed"
    });

    test.fixme('An empty waitlist says so @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @api @ui @op:Waitlist.listWaitlist
        // Given a coordinator
        // And a Shift "Saturday Food Sort" with nobody waitlisted
        // When the coordinator opens the "Saturday Food Sort" Shift record
        // Then the Waitlist card says nobody is waiting
        // And it shows no Promote button
    });

    test.fixme('Promote on a full shift shows the reason on the card @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @api @ui @op:Waitlist.promoteManually @negative
        // Given a coordinator
        // And a Shift "Saturday Food Sort" with 2 People Needed, 2 Confirmed Assignments, and Ana Ruiz waitlisted at position 1
        // And the coordinator has the Shift record open
        // When the coordinator clicks Promote next to Ana on the Waitlist card
        // Then the card shows the message for "PW_Error_Asg_Shift_Full"
        // And Ana is still first on the card
    });

    test.fixme('A waitlist of 200 people pages on the shift record @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @ui @op:Waitlist.listWaitlist @bulk
        // Given a coordinator
        // And a full Shift "Big Day" with 200 people waitlisted
        // When the coordinator opens the "Big Day" Shift record
        // Then the Waitlist card shows the people a page at a time, in line order, and can page to the last person
    });

    test.fixme('The Waitlist card works with the keyboard alone @card:WTL-003', { tag: '@ui' }, async () => {
        // Tags: @card:WTL-003 @ui @a11y
        // Given a coordinator has a full Shift record open with 3 people on the Waitlist card
        // When the coordinator promotes a person using only the keyboard
        // Then every control on the card is reachable with Tab and shows a visible focus ring
        // And the sa11y accessibility check finds no violations
    });
});
