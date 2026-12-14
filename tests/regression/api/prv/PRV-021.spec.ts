// Regression script for PRV-021 (API, through the Apex REST resources): Find payout batches and read their payouts.
// Skeleton written by tools/generators/regression from the @card:PRV-021 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-021 Find payout batches and read their payouts', () => {
    test.fixme('Staff find payout batches, newest first @card:PRV-021', { tag: '@api' }, async () => {
        // Tags: @card:PRV-021 @api @op:ProviderSlots.listPayoutBatches
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Payout Batches "PB-1" (Completed), "PB-2" (Approved), and "PB-3" (Draft), made in that order
        // When Casey calls ProviderSlots.listPayoutBatches with no statuses
        // Then the answer lists PB-3, PB-2, and PB-1, in that order, each with its payouts, total, and over-limit count
        // And with statuses ["Draft"] the answer lists only PB-3
    });

    test.fixme(
        "A batch's payouts come 200 at a time, and the held ones on request @card:PRV-021",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-7" with 250 Payouts, 3 of them with Over Yearly Limit checked
            // When Casey calls ProviderSlots.getPayoutBatch for PB-7
            // Then the answer has 200 payouts and a nextPayoutId, and canManage is true
            // And the call with that nextPayoutId as afterPayoutId answers the other 50 and no nextPayoutId
            // And the call with overLimitOnly true answers the 3 held payouts
        }
    );

    test.fixme('Someone who cannot read payout batches is refused @card:PRV-021', { tag: '@api' }, async () => {
        // Tags: @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch @negative @security
        // Given a staff user "Eve Events" with the "Portwood Event Staff" permission set group
        // And a Draft Payout Batch "PB-7"
        // When Eve calls ProviderSlots.listPayoutBatches and ProviderSlots.getPayoutBatch for PB-7
        // Then both answer "PW_Error_Not_Authorized" and nothing about PB-7 comes back
    });
});
