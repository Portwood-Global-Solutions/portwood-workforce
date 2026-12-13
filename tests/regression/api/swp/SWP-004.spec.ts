// Regression script for SWP-004 (API, through the Apex REST resources): Swap a shift.
// Skeleton written by tools/generators/regression from the @card:SWP-004 scenarios in
// score/acceptance/swp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SWP-004 Swap a shift', () => {
    test.fixme('A volunteer offers a shift and another claims it @card:SWP-004', { tag: '@api' }, async () => {
        // Tags: @card:SWP-004 @api @ui @op:Swaps.offerMyShift @op:Swaps.listSwapOffers @op:Swaps.claimSwap @guest
        // Given Portwood Settings has Approve Swaps Automatically false
        // And a shift "Saturday Food Sort" that starts in 5 days
        // And a volunteer "Ben Cole" with a Confirmed Assignment on it
        // And a volunteer "Ana Ruiz" who is eligible for it and free at that time
        // And Ben is signed in to the portal
        // When Ben taps Offer to swap on "Saturday Food Sort" in My schedule, and then Ana, signed in to the portal, opens Swaps and taps Take this shift on it
        //   """
        //   {{site}}/#/swaps
        //   """
        // Then Ana sees that her claim is waiting for a coordinator
        // And Ben's swap has Status "Claimed" and Claimed By Ana
        // And Ben's My schedule still shows "Saturday Food Sort" until the swap is approved
    });

    test.fixme('A claim needs approval when the org says so @card:SWP-004', { tag: '@api' }, async () => {
        // Tags: @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest
        // Given Portwood Settings has Approve Swaps Automatically false
        // And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
        // And a volunteer "Ana Ruiz" who is eligible for it
        // And Ana is signed in to the portal with Swaps open
        // When Ana taps Take this shift on "Saturday Food Sort"
        // Then Ana sees "Waiting for approval" on the shift
        // And "Saturday Food Sort" is not in Ana's My schedule yet
        // And the coordinator's Swaps screen lists the claim
    });

    test.fixme(
        'A claim is booked at once when the org approves swaps automatically @card:SWP-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest
            // Given Portwood Settings has Approve Swaps Automatically true
            // And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
            // And a volunteer "Ana Ruiz" who is eligible for it
            // And Ana is signed in to the portal with Swaps open
            // When Ana taps Take this shift on "Saturday Food Sort"
            // Then Ana sees that the shift is hers
            // And "Saturday Food Sort" is in Ana's My schedule
        }
    );

    test.fixme('An offer can be taken back before it is claimed @card:SWP-004', { tag: '@api' }, async () => {
        // Tags: @card:SWP-004 @api @ui @op:Swaps.withdrawMyOffer @guest
        // Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment and nobody claimed it
        // And Ben is signed in to the portal with Swaps open
        // When Ben taps Take back on his "Saturday Food Sort" offer
        // Then Ben's offer no longer shows on Swaps
        // And Ben's swap has Status "Withdrawn"
        // And "Saturday Food Sort" is still in Ben's My schedule
    });

    test.fixme('A shift that starts too soon cannot be offered @card:SWP-004', { tag: '@api' }, async () => {
        // Tags: @card:SWP-004 @api @ui @op:Swaps.offerMyShift @guest @negative
        // Given a volunteer "Ana Ruiz" with a Confirmed Assignment on "Morning Delivery", which starts in 1 hour
        // And Ana is signed in to the portal with My schedule open
        // When Ana taps Offer to swap on "Morning Delivery"
        // Then the step shows the message for "PW_Error_Swp_Too_Late"
        // And no Shift Swap is created
    });

    test.fixme('A shift someone else just claimed says so @card:SWP-004', { tag: '@api' }, async () => {
        // Tags: @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest @negative
        // Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
        // And Ana is signed in to the portal with Swaps open, showing Ben's offer
        // And "Cara Diaz" claims the offer before Ana taps
        // When Ana taps Take this shift on "Saturday Food Sort"
        // Then the step shows the message for "PW_Error_Swp_Already_Claimed"
        // And the offer leaves Ana's list
    });
});
