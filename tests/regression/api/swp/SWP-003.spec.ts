// Regression script for SWP-003 (API, through the Apex REST resources): Approve swaps and find cover.
// Skeleton written by tools/generators/regression from the @card:SWP-003 scenarios in
// score/acceptance/swp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SWP-003 Approve swaps and find cover', () => {
    test.fixme('A coordinator approves a swap and both schedules change @card:SWP-003', { tag: '@api' }, async () => {
        // Tags: @card:SWP-003 @api @ui @op:Swaps.listSwapsForApproval @op:Swaps.decideSwaps
        // Given a coordinator has the Console open on Swaps
        //   """
        //   {{org}}/lightning/n/PW_Console#/swaps
        //   """
        // And a volunteer "Ben Cole" whose "Saturday Food Sort" offer was claimed by "Ana Ruiz", who is eligible
        // When the coordinator checks Ben's swap and clicks Approve
        // Then the swap leaves the waiting list and the screen says 1 swap was approved
        // And Ana has a Confirmed Assignment on "Saturday Food Sort" and Ben's Assignment is "Cancelled"
        // And Ana's portal schedule shows "Saturday Food Sort" and Ben's no longer does
        // And a "Swap approved" email (PW_Swap_Approved) is queued for Ana and for Ben
    });

    test.fixme(
        'Approving a swap for someone no longer eligible says why on the screen @card:SWP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:SWP-003 @api @ui @op:Swaps.decideSwaps @negative
            // Given a coordinator has the Console open on Swaps
            // And a volunteer "Ben Cole" whose "Warehouse Lift" offer was claimed by "Ana Ruiz", who has since lost her "Safe Lifting" credential
            // When the coordinator checks Ben's swap and clicks Approve
            // Then the step shows the message for "PW_Error_Asg_Not_Eligible" next to Ben's swap
            // And Ben's swap stays on the waiting list
        }
    );

    test.fixme('A cover request reaches the best matches first @card:SWP-003', { tag: '@api' }, async () => {
        // Tags: @card:SWP-003 @api @ui @op:Swaps.requestCoverage @op:Swaps.listCoverage
        // Given a coordinator has the Console open on Swaps
        // And a shift "Saturday Food Sort" that starts in 2 days with 2 open spots
        // And Matching.scoreForShift ranks "Ben Cole" and "Cara Diaz" highest among eligible volunteers, and "Dev Shah" lower
        // When the coordinator clicks Find cover on "Saturday Food Sort", asks for 2 people, and confirms
        // Then the Coverage tab shows one Open request for "Saturday Food Sort" with 1 wave sent
        // And a "Cover needed" email (PW_Cover_Needed) is queued for Ben and for Cara
        // And no email is queued for Dev in the first wave
    });

    test.fixme('Find cover with no number of people says what to fix @card:SWP-003', { tag: '@api' }, async () => {
        // Tags: @card:SWP-003 @api @ui @op:Swaps.requestCoverage @negative
        // Given a coordinator has the Console open on Swaps
        // And a shift "Saturday Food Sort" that starts in 2 days
        // When the coordinator clicks Find cover on "Saturday Food Sort", asks for 0 people, and confirms
        // Then the step shows the message for "PW_Error_Validation"
        // And no Coverage Request is created
    });

    test.fixme('A filled cover request closes @card:SWP-003', { tag: '@api' }, async () => {
        // Tags: @card:SWP-003 @api @ui @op:Swaps.listCoverage
        // Given a coordinator has the Console open on Swaps
        // And a shift "Saturday Food Sort" with an Open Coverage Request for 1 spot
        // And "Ben Cole" took the open spot, and the next coverage wave run marked the request Filled
        // When the coordinator opens the Coverage tab and shows Open and Filled requests
        // Then "Saturday Food Sort" shows as Filled, with 1 of 1 spots filled
        // And it is not in the list of Open requests
    });
});
