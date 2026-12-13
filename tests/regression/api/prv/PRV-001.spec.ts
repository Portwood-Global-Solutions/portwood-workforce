// Regression script for PRV-001 (API, through the Apex REST resources): Provider slots service: slots.
// Skeleton written by tools/generators/regression from the @card:PRV-001 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-001 Provider slots service: slots', () => {
    test.fixme("Each slot's adapter and whether it is ready @card:PRV-001", { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.getSlotStatuses
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Background Checks slot uses the "Demo" adapter
        // When "Adrian Admin" calls ProviderSlots.getSlotStatuses
        // Then the call succeeds and returns these SlotStatuses:
        //   | slot              | adapterKind | ready |
        //   | Background Check  | Demo        | true  |
        //   | Payment           | Manual      | true  |
        //   | Donation          | Manual      | true  |
        //   | Stipend           | Manual      | true  |
    });

    test.fixme('Get slot statuses runs in user mode @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.getSlotStatuses @negative @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls ProviderSlots.getSlotStatuses
        // Then the call returns no rows or is refused
    });

    test.fixme(
        "Pick a slot's adapter; saving checks that the Flow or class exists @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-001 @api @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And an active autolaunched Flow "Demo_Background_Check_Adapter" is in the org
            // When "Adrian Admin" calls ProviderSlots.configureSlot with:
            //   """json
            //   { "input": { "slot": "Background Check", "adapterKind": "Flow", "adapterName": "Demo_Background_Check_Adapter" } }
            //   """
            // Then the call succeeds and returns a SlotStatus with adapterKind "Flow", adapterName "Demo_Background_Check_Adapter", and ready true
            // And ProviderSlots.getSlotStatuses then shows the Background Checks slot on the Flow adapter
        }
    );

    test.fixme(
        "Configure slot is refused: Portwood can't find that Flow or Apex class. Check the name @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-001 @api @op:ProviderSlots.configureSlot @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Adrian Admin" calls ProviderSlots.configureSlot with:
            //   """json
            //   { "input": { "slot": "Payment", "adapterKind": "Apex", "adapterName": "NoSuchPaymentAdapter" } }
            //   """
            // Then the call is refused with "PW_Error_Prv_Bad_Adapter"
            // And the Payments slot still uses the Manual adapter
        }
    );

    test.fixme('Configure slot is refused when an answer is missing @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.configureSlot @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And these cases, each tried on its own:
        //   | slot              | kind      | name |
        //   | Background Check  | Flow      |      |
        //   | Payment           | Apex      |      |
        //   | Coffee            | Manual    |      |
        //   | Stipend           | Telepathy |      |
        // When "Adrian Admin" calls ProviderSlots.configureSlot with slot the case's slot, adapterKind the case's kind, and adapterName the case's name
        // Then the call is refused with "PW_Error_Validation"
        // And the slot keeps its adapter
    });

    test.fixme(
        'Send a test request through a slot and report whether a result came back @card:PRV-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-001 @api @op:ProviderSlots.sendTestRequest
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Background Check"
            // Then a "Provider Request" event (PW_Provider_Request__e) is published with:
            //   | field                      | value            |
            //   | Slot (PW_Slot__c)          | Background Check |
            //   | Adapter Name (PW_Adapter_Name__c) | Demo      |
            //   | Action (PW_Action__c)      | Test             |
            // And the call returns a SlotStatus with ready true and lastTestAt now
            // And no Background Check record is created or changed by the test
        }
    );

    test.fixme(
        "Send test request is refused: This provider isn't set up yet. Finish the Plug in a provider steps @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-001 @api @op:ProviderSlots.sendTestRequest @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Payments slot uses the "Apex" adapter with a class name that no longer exists
            // When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Payment"
            // Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
            // And no Provider Request event is published
        }
    );

    test.fixme('Store gifts from the donation slot @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.recordGifts @system
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // When the system calls ProviderSlots.recordGifts through the Record Gift Flow action (PW_RecordGiftAction) with:
        //   """json
        //   { "gifts": [ { "contactId": "{Contact Ava Reed}", "amount": 50.00, "giftDate": "{today}", "providerReference": "DEMO-GIFT-0001" } ] }
        //   """
        // Then the call returns 1 RecordResult with success true
        // And one Gift (PW_Gift__c) is saved with:
        //   | field                                   | value          |
        //   | Donor (PW_Contact__c)                   | Ava Reed       |
        //   | Amount (PW_Amount__c)                   | 50.00          |
        //   | Gift Date (PW_Gift_Date__c)             | today          |
        //   | Status (PW_Status__c)                   | Received       |
        //   | Provider Reference (PW_Provider_Ref__c) | DEMO-GIFT-0001 |
    });

    test.fixme('Record gifts is refused for a gift already recorded @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a Gift for "Ava Reed" with Provider Reference "DEMO-GIFT-0001"
        // When the system calls ProviderSlots.recordGifts with a gift for "Ava Reed" with providerReference "DEMO-GIFT-0001"
        // Then the RecordResult for that gift has success false and errorKey "PW_Error_Prv_Replayed_Result"
        // And "Ava Reed" still has exactly one Gift with Provider Reference "DEMO-GIFT-0001"
    });

    test.fixme('Record gifts is refused for more than 200 gifts @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // When the system calls ProviderSlots.recordGifts with 201 gifts
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Gift is saved
    });

    test.fixme('Store 200 gifts in one call @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.recordGifts @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 volunteers
        // When the system calls ProviderSlots.recordGifts with one gift for each of the 200 volunteers, each with its own providerReference
        // Then the call returns 200 RecordResults with success true
        // And 200 Gifts are saved
        // And the call uses at most 2 SOQL queries, 1 DML statement, and 1000 ms of CPU
    });

    test.fixme(
        "The org's donation link for the Give button, or none when the slot is off @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-001 @api @op:ProviderSlots.getGiveLink @public
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Donations slot uses the "Demo" adapter with the donation link "https://give.example.org/riverside"
            // When a visitor with no session posts to portwood/v1/provider-slots/getGiveLink with no session field
            // Then the answer is HTTP 200 with the string "https://give.example.org/riverside"
            // And the answer carries no other field
        }
    );

    test.fixme('The Give link is empty when the donation slot is off @card:PRV-001', { tag: '@api' }, async () => {
        // Tags: @card:PRV-001 @api @op:ProviderSlots.getGiveLink @public
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Donations slot has no active adapter
        // When a visitor with no session posts to portwood/v1/provider-slots/getGiveLink with no session field
        // Then the answer is HTTP 200 with no link
    });
});
