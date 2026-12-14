// Regression script for PRV-003 (API, through the Apex REST resources): Provider slots service: payments.
// Skeleton written by tools/generators/regression from the @card:PRV-003 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

// Reviewed by PRV-010. Every scenario here waits for a helper the regression harness does not have
// yet; each test.fixme names it. They stay fixme, so this card stays open until those helpers land.

test.describe('PRV-003 Provider slots service: payments', () => {
    test.fixme('Publish a checkout request for paid registrations @card:PRV-003', { tag: '@api' }, async () => {
        // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
        // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
        // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
        // Tags: @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Payments slot uses the "Demo" adapter
        // And an Event "Spring Gala" with a Ticket Type "Dinner" with Price 40.00
        // And "Ava Reed" has a Registration "R-1" for "Spring Gala" with Ticket Type "Dinner", Amount Due 40.00, and Payment Status "Pending"
        // When the system calls ProviderSlots.requestCheckout with:
        //   """json
        //   { "registrationIds": ["{Registration R-1}"] }
        //   """
        // Then the call returns 1 ProviderRequestResult with published true
        // And one Payment (PW_Payment__c) is saved with Registration "R-1", For "Registration", Amount 40.00, and Status "Pending"
        // And a "Provider Request" event (PW_Provider_Request__e) is published with Slot "Payment", Record ID of that Payment, and a Correlation ID equal to the requestKey
    });

    test.fixme('Request checkout is refused when the slot is not ready @card:PRV-003', { tag: '@api' }, async () => {
        // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
        // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
        // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
        // It also needs a setup helper for a Payments adapter that names a class that no longer exists.
        // Tags: @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Payments slot uses the "Apex" adapter with a class name that no longer exists
        // When the system calls ProviderSlots.requestCheckout for Registration "R-1"
        // Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
        // And no Payment is saved
    });

    test.fixme(
        'Request checkout is refused for more than 200 registrations @card:PRV-003',
        { tag: '@api' },
        async () => {
            // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
            // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
            // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
            // Tags: @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When the system calls ProviderSlots.requestCheckout with 201 registrationIds
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('Publish 200 checkout requests in one call @card:PRV-003', { tag: '@api' }, async () => {
        // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
        // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
        // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
        // Tags: @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Payments slot uses the "Demo" adapter
        // And 200 Registrations with Amount Due 40.00 and Payment Status "Pending"
        // When the system calls ProviderSlots.requestCheckout with all 200 registrationIds
        // Then 200 Payments are saved and 200 Provider Request events are published
        // And the call uses at most 3 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'Store payment results and confirm or release the registrations @card:PRV-003',
        { tag: '@api' },
        async () => {
            // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
            // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
            // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
            // Tags: @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ava Reed" has a Registration "R-1" with Payment Status "Pending" and a Payment with requestKey "{request key 1}"
            // And "Ben Ortiz" has a Registration "R-2" with Payment Status "Pending" and a Payment with requestKey "{request key 2}"
            // When the Demo adapter answers through the Record Payment action (PW_RecordPaymentAction) with:
            //   """json
            //   { "results": [
            //       { "requestKey": "{request key 1}", "registrationId": "{Registration R-1}", "status": "Paid", "amount": 40.00, "providerReference": "DEMO-PAY-0001" },
            //       { "requestKey": "{request key 2}", "registrationId": "{Registration R-2}", "status": "Failed", "amount": 40.00, "providerReference": "DEMO-PAY-0002" }
            //   ] }
            //   """
            // Then the call returns 2 RecordResults with success true
            // And Registration "R-1" has Payment Status "Paid", Status "Registered", and Payment Reference "DEMO-PAY-0001"
            // And the Payment for "R-1" has Status "Paid" and Paid On now
            // And Registration "R-2" has Payment Status "Failed" and its spot is released
            // And a receipt Message is logged for "Ava Reed" with Related Record ID set to "R-1"
        }
    );

    test.fixme(
        'Record payment results refuses unknown and repeated results @card:PRV-003',
        { tag: '@api' },
        async () => {
            // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
            // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
            // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
            // Tags: @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @system
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And these cases, each tried on its own:
            //   | state                                | key                | labelKey                     |
            //   | with Status "Pending"                | not-a-real-request | PW_Error_Prv_Unknown_Request |
            //   | whose Paid result was already stored | {request key 1}    | PW_Error_Prv_Replayed_Result |
            // And "Ava Reed" has a Registration "R-1" and a Payment with requestKey "{request key 1}" the case's state
            // When the system calls ProviderSlots.recordPaymentResults with a Paid result for "R-1" and requestKey the case's key
            // Then the RecordResult has success false and errorKey the case's labelKey
            // And Registration "R-1" is unchanged
        }
    );

    test.fixme('Store 200 payment results in one call @card:PRV-003', { tag: '@api' }, async () => {
        // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
        // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
        // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
        // Tags: @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Registrations each with a Pending Payment and a known requestKey
        // When the system calls ProviderSlots.recordPaymentResults with a Paid result for each
        // Then the call returns 200 RecordResults with success true
        // And the call uses at most 3 SOQL queries, 3 DML statements, and 1500 ms of CPU
    });

    test.fixme('A guest checkout publishes only its own booking @card:PRV-003', { tag: '@api' }, async () => {
        // Not built yet: needs the guest event booking (EVT-003, PW_EventRegistrationOnlineService), not merged.
        // requestCheckout is internal: only that booking calls it, and only a checkout makes a Payment with a
        // request key. The guest helper (PLT-012) is here; the org has only the booking's stub.
        // Tags: @card:PRV-003 @api @op:ProviderSlots.requestCheckout @system @security
        // Given the payments slot is set up
        // And a Published Event "Spring Fun Run" with Ticket Type "Supporter" at price 25.00
        // And no session
        // When anyone books one "Supporter" ticket with email "noa.park@example.org"
        // Then one PW_Provider_Request__e is published, from PW_ProviderSlotsPaymentsSystem, for Noa's Registration
        // And its Record ID and payload name only that Registration and its amount, and no other Contact or Registration
        // And the site guest user has no Create access on PW_Provider_Request__e
    });

    test.fixme(
        'A payment result needs the provider intake permission and an open request @card:PRV-003',
        { tag: '@api' },
        async () => {
            // Not built yet: needs an open checkout request, which only the guest event booking makes (EVT-003,
            // PW_EventRegistrationOnlineService, not merged). The persona helper (PLT-012) is here.
            // Tags: @card:PRV-003 @api @op:ProviderSlots.recordPaymentResults @negative @security
            // Given Noa's Registration has Payment Status "Pending" and an open checkout request "{request key 2}"
            // When a user without PW_Provider_Intake records a Paid result for "{request key 2}"
            // Then the result fails with "PW_Error_Not_Authorized"
            // When a user who holds PW_Provider_Intake records a Paid result for a Correlation ID Portwood never sent
            // Then the result fails with "PW_Error_Prv_Unknown_Request"
            // And Noa's Registration still has Payment Status "Pending"
        }
    );
});
