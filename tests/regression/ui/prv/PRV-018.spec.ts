// Regression script for PRV-018 (UI, through the screens): Approve a payout batch before it is paid.
// Skeleton written by tools/generators/regression from the @card:PRV-018 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-018 Approve a payout batch before it is paid', () => {
    test.fixme('A coordinator approves a payout batch and it is sent @card:PRV-018', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-018 @api @ui @op:ProviderSlots.approvePayoutBatch
        // Given the Stipends slot uses the "Demo" adapter
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Draft Payout Batch "PB-5" with Pending Payouts for "Ava Reed" and "Ben Ortiz"
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/providers/stipends", opens "PB-5", and clicks the blue Approve and send button, and confirms
        // Then the batch shows as Approved, in words and with an icon
        // And ProviderSlots.approvePayoutBatch was called once, and 2 Outgoing Provider Requests with Action "Send" are saved
    });

    test.fixme(
        'Payouts over the yearly limit stay held unless a note says why @card:PRV-018',
        { tag: '@ui' },
        async () => {
            // Tags: @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @negative
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-6" with a Payout for "Ben Ortiz" that has Over Yearly Limit checked
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens "PB-6" on the Stipends screen
            // Then "Ben Ortiz"'s payout is marked over the yearly limit, in words and with an icon, and held
            // When "Casey Coordinator" checks Send the held ones too and leaves the note blank, then clicks Approve and send
            // Then the PW_Error_Prv_Needs_Note message shows in plain words next to the note, and nothing is sent
        }
    );

    test.fixme('Approve batch works with the keyboard alone @card:PRV-018', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @a11y
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Draft Payout Batch "PB-7" with 200 Pending Payouts
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens "PB-7" and approves it using only the keyboard
        // Then every control is reachable with visible focus, the list of 200 payouts stays usable, and axe finds no WCAG 2.1 AA violations
    });
});
