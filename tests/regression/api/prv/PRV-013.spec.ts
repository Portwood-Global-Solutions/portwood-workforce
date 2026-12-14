// Regression script for PRV-013 (API, through the Apex REST resources): Provider slots service: send every provider request from the outbox change-event trigger, signed.
// Skeleton written by tools/generators/regression from the @card:PRV-013 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-013 Provider slots service: send every provider request from the outbox change-event trigger, signed', () => {
    test.fixme(
        'A saved provider request goes out from the change-event trigger as the Automated Process user, signed @card:PRV-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-013 @api @op:ProviderSlots.publishProviderRequests @system @security
            // Given the Payments slot uses the "Demo" adapter
            // And no session
            // When anyone books one paid ticket on the portal, which saves a Pending Payment "P-1" with a Request ID and an Outgoing Provider Request for it
            // And the change event for that Outgoing Provider Request reaches PW_ProviderOutboxChangeTrigger
            //   """
            //   PW_Provider_Outbox__c (PW_Correlation_Id__c, PW_Sent_On__c, PW_Attempts__c); PW_Payment__c (PW_Request_Sent_On__c); PW_Provider_Request__e (PW_Signature__c)
            //   """
            // Then one PW_Provider_Request__e is published by the Automated Process user, with Slot "Payment", Record ID of "P-1", and its Request ID as Correlation ID
            // And PW_ProviderRequestSigner.isValid is true for it, and false once any of its fields is changed
            // And the Outgoing Provider Request has Sent On set, and "P-1" has Request Sent On set
            // And the site guest has no Create on PW_Provider_Request__e
        }
    );

    test.fixme(
        'The hourly job has provider requests the trigger missed sent again, once @card:PRV-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-013 @api @op:ProviderSlots.retryProviderRequests @system @negative
            // Given an Outgoing Provider Request "Q-2" for a Pending Payment, saved 20 minutes ago, with Sent On blank and Send Attempts 0
            // And an Outgoing Provider Request "Q-3" with Sent On set an hour ago
            // And an Outgoing Provider Request "Q-4", unsent, with Send Attempts 5
            // When PW_ProviderRequestJob runs
            // Then "Q-2" has Send Attempts 1, and its change event has the trigger publish exactly one PW_Provider_Request__e for it
            // And the job itself publishes nothing
            // And "Q-3" is unchanged, and "Q-4" has Send Attempts 6 and was logged only once, at its fifth attempt
        }
    );

    test.fixme('The package never turns on Change Data Capture by itself @card:PRV-013', { tag: '@api' }, async () => {
        // Tags: @card:PRV-013 @api @security
        // Given the package folders force-app/core and force-app/portal
        // When the repository checks run
        // Then neither folder holds a PlatformEventChannelMember
        // And force-app/scratch-only, which sfdx-project.json lists with no package, holds the one for Outgoing Provider Request
    });

    test.fixme('Send 200 saved provider requests in one call @card:PRV-013', { tag: '@api' }, async () => {
        // Tags: @card:PRV-013 @api @op:ProviderSlots.publishProviderRequests @system @bulk
        // Given the Payments, Background Checks, and Stipends slots use the "Demo" adapter
        // And 200 unsent Outgoing Provider Requests for Pending Payments, Background Checks waiting to be ordered, and Pending Payouts of an approved batch
        // When the system calls ProviderSlots.publishProviderRequests with all 200 requestIds
        // Then the answer is 200, and 200 signed Provider Request events are published
        // And each Payment has Request Sent On, each Background Check has Status "Requested" and Requested On, and each Payout has Status "Sent"
        // And the call uses at most 5 SOQL queries, 4 DML statements, and 2000 ms of CPU
    });

    test.fixme('No person can create or read a Provider Request event @card:PRV-013', { tag: '@api' }, async () => {
        // Tags: @card:PRV-013 @api @negative @security
        // Given staff users with the "Portwood Admin", "Portwood Coordinator", "Portwood Safety Officer", and "Portwood Event Staff" permission set groups, and a portal login
        // When each of them posts to sobjects/PW_Provider_Request__e with Slot "Stipend", a made-up Record ID and Correlation ID, and details {"amount":5000}
        // Then each is refused for lack of access, and no event is published
        // And none of them can subscribe to or query PW_Provider_Request__e
        // And no Portwood permission set grants Create or Read on PW_Provider_Request__e
    });
});
