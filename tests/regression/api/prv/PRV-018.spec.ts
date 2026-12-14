// Regression script for PRV-018 (API, through the Apex REST resources): Approve a payout batch before it is paid.
// Skeleton written by tools/generators/regression from the @card:PRV-018 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-018 Approve a payout batch before it is paid', () => {
    test.fixme('A coordinator approves a payout batch and it is sent @card:PRV-018', { tag: '@api' }, async () => {
        // Tags: @card:PRV-018 @api @ui @op:ProviderSlots.approvePayoutBatch
        // Given the Stipends slot uses the "Demo" adapter
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Draft Payout Batch "PB-5" with Pending Payouts for "Ava Reed" and "Ben Ortiz"
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/providers/stipends", opens "PB-5", and clicks the blue Approve and send button, and confirms
        // Then the batch shows as Approved, in words and with an icon
        // And ProviderSlots.approvePayoutBatch was called once, and 2 Outgoing Provider Requests with Action "Send" are saved
    });
});
