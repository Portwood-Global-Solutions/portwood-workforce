// Regression script for PRV-014 (API, through the Apex REST resources): Provider slots service: test requests for admins only, and checkouts and payment results checked.
// Skeleton written by tools/generators/regression from the @card:PRV-014 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-014 Provider slots service: test requests for admins only, and checkouts and payment results checked', () => {
    test.fixme(
        'Only admins send a test request, and it goes out through the outbox @card:PRV-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-014 @api @op:ProviderSlots.sendTestRequest @negative @security
            // Given the Background Checks slot uses the "Demo" adapter
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Erin Events" with the "Portwood Event Staff" permission set group
            // When "Erin Events" calls ProviderSlots.sendTestRequest with slot "Background Check"
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And no Outgoing Provider Request is saved
            // When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Background Check"
            // Then one Outgoing Provider Request (PW_Provider_Outbox__c) is saved with Slot "Background Check", Adapter Name "Demo", and Action "Test"
            // And the call itself publishes no PW_Provider_Request__e
        }
    );

    test.fixme(
        'A checkout request is saved, never published, and priced from the registration @card:PRV-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-014 @api @op:ProviderSlots.requestCheckout @system @security
            // Given the Payments slot uses the "Demo" adapter
            // And "Ava Reed" has a Registration "R-1" with Amount Due 40.00 and Payment Status "Pending"
            // And "Ava Reed" has a Registration "R-2" with Payment Status "Pending" and an open Pending Payment
            // And "Ava Reed" has a Registration "R-3" with Payment Status "Paid"
            // When the system calls ProviderSlots.requestCheckout with "R-1", "R-2", and "R-3"
            // Then one Payment is saved, for "R-1", with Amount 40.00, and one Outgoing Provider Request with Action "Checkout" for it
            // And "R-2" and "R-3" get no new Payment and no request
            // And the call publishes no PW_Provider_Request__e
        }
    );

    test.fixme('A payment result must match the amount due @card:PRV-014', { tag: '@api' }, async () => {
        // Tags: @card:PRV-014 @api @op:ProviderSlots.recordPaymentResults @system @negative @security
        // Given "Ava Reed" has a Payment "P-1" with Amount 40.00, Status "Pending", and request key "{request key 4}"
        // And a user who holds PW_Provider_Intake runs the Record Payment action
        // And these cases, each tried on its own:
        //   | result                                                    |
        //   | Paid with amount 0.01                                     |
        //   | Paid with amount -5.00                                    |
        //   | Paid with amount 400.00                                   |
        // When the action records the case's result for "{request key 4}"
        // Then that result fails with "PW_Error_Prv_Wrong_Amount"
        // And "P-1" keeps Amount 40.00 and Status "Pending", and the Registration is not confirmed
        // When the action records Paid with amount 40.00, then Refunded with amount 30.00, then Refunded with amount 20.00
        // Then "P-1" has Amount Received 40.00 and Refunded Amount 30.00, Amount stays 40.00, and the last result fails with "PW_Error_Prv_Wrong_Amount"
    });
});
