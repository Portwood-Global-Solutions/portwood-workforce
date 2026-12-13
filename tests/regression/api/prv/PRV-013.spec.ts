// Regression script for PRV-013 (API, through the Apex REST resources): Provider slots service: send checkout requests from a flow.
// Skeleton written by tools/generators/regression from the @card:PRV-013 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-013 Provider slots service: send checkout requests from a flow', () => {
    test.fixme(
        'A saved checkout request goes out from the flow as the Automated Process user @card:PRV-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-013 @api @op:ProviderSlots.publishCheckoutRequests @system
            // Given the Payments slot uses the "Demo" adapter
            // And no session
            // When anyone books one paid ticket on the portal, which saves a Pending Payment "P-1" with a Request ID
            // And the scheduled path of the flow PW_Payment_Request_Publish runs
            //   """
            //   PW_Payment__c (PW_Status__c, PW_Request_Id__c, PW_Request_Sent_On__c); PW_Provider_Request__e
            //   """
            // Then one PW_Provider_Request__e is published by the Automated Process user, with Slot "Payment", Record ID of "P-1", and its Request ID as Correlation ID
            // And "P-1" has Request Sent On set
        }
    );

    test.fixme(
        'The hourly job sends checkout requests the flow missed, once @card:PRV-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-013 @api @op:ProviderSlots.publishCheckoutRequests @system @negative
            // Given a Pending Payment "P-2" with a Request ID, saved 20 minutes ago, with Request Sent On blank
            // And a Pending Payment "P-3" with Request Sent On set an hour ago, and a Paid Payment "P-4" never sent
            // When PW_CheckoutRequestJob runs twice
            // Then exactly one PW_Provider_Request__e is published, for "P-2"
            // And "P-2" has Request Sent On set, and "P-3" and "P-4" are unchanged
        }
    );

    test.fixme('Send 200 saved checkout requests in one call @card:PRV-013', { tag: '@api' }, async () => {
        // Tags: @card:PRV-013 @api @op:ProviderSlots.publishCheckoutRequests @system @bulk
        // Given the Payments slot uses the "Demo" adapter
        // And 200 Pending Payments with a Request ID and Request Sent On blank
        // When the system calls ProviderSlots.publishCheckoutRequests with all 200 paymentIds
        // Then the answer is 200, and 200 Provider Request events are published
        // And the call uses at most 2 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });
});
