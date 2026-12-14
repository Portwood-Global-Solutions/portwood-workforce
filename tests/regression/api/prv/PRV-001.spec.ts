// Regression script for PRV-001 (API, through the Apex REST resources): Provider slots service: slots.
// Skeleton written by tools/generators/regression from the @card:PRV-001 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import {
    aloneWithTheSlots,
    RUN,
    consoleCall,
    consoleOk,
    count,
    day,
    expectRefused,
    invoke,
    query,
    slotStatuses,
    useAdapter,
    volunteers,
    type RecordResult,
    type SlotStatus
} from './prvSupport.ts';

// Filled in by PRV-010. The scripts run as the org's admin (the runner's CLI user); the provider answers
// go through the invocable actions, as a Flow would. Picking an adapter changes the org for every
// script, so the PRV specs run one at a time (PW_REGRESSION_WORKERS=1). A test.fixme left here names
// the helper it waits for (persona users, a portal session or the site address, or a way to set up a
// record no card operation makes).

interface Gift {
    PW_Contact__c: string;
    PW_Amount__c: number;
    PW_Gift_Date__c: string;
    PW_Status__c: string;
    PW_Provider_Ref__c: string;
}

function gift(contactId: string, providerReference: string, amount = 50) {
    return { contactId, amount, giftDate: day(), providerReference };
}

test.describe('PRV-001 Provider slots service: slots', () => {
    test.describe.configure({ mode: 'serial' });

    test("Each slot's adapter and whether it is ready @card:PRV-001", { tag: '@api' }, async ({ orgApi }) => {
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
        await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Demo' });
        for (const slot of ['Payment', 'Donation', 'Stipend'] as const) {
            await useAdapter(orgApi, { slot, adapterKind: 'Manual' });
        }
        const rows = await consoleOk<SlotStatus[]>(orgApi, 'getSlotStatuses');
        expect(rows.map(({ slot, adapterKind, ready }) => ({ slot, adapterKind, ready }))).toEqual([
            { slot: 'Background Check', adapterKind: 'Demo', ready: true },
            { slot: 'Payment', adapterKind: 'Manual', ready: true },
            { slot: 'Donation', adapterKind: 'Manual', ready: true },
            { slot: 'Stipend', adapterKind: 'Manual', ready: true }
        ]);
    });

    test('Get slot statuses runs in user mode @card:PRV-001', { tag: '@api' }, async ({ asPersona }) => {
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
        const una = await asPersona('Una Unlisted');
        const response = await una.api.request.post(apexRest('console/provider-slots/getSlotStatuses'), { data: {} });
        // Una holds no Portwood permission set: no rows, or a refusal.
        if (response.status() === 200) {
            expect(await response.json()).toEqual([]);
        } else {
            expect(response.status()).toBeGreaterThanOrEqual(400);
        }
    });

    test.fixme(
        "Pick a slot's adapter; saving checks that the Flow or class exists @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Not built yet: needs a fixture Flow. No active autolaunched Flow named Demo_Background_Check_Adapter
            // ships or is made by a card operation, and the scripts may not deploy one.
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

    test(
        "Configure slot is refused: Portwood can't find that Flow or Apex class. Check the name @card:PRV-001",
        { tag: '@api' },
        async ({ orgApi }) => {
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
            await useAdapter(orgApi, { slot: 'Payment', adapterKind: 'Manual' });
            const response = await consoleCall(orgApi, 'configureSlot', {
                input: { slot: 'Payment', adapterKind: 'Apex', adapterName: 'NoSuchPaymentAdapter', giveUrl: null }
            });
            await expectRefused(response, 'PW_Error_Prv_Bad_Adapter');
            expect((await slotStatuses(orgApi)).get('Payment')?.adapterKind).toBe('Manual');
        }
    );

    test('Configure slot is refused when an answer is missing @card:PRV-001', { tag: '@api' }, async ({ orgApi }) => {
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
        for (const slot of ['Background Check', 'Payment', 'Stipend'] as const) {
            await useAdapter(orgApi, { slot, adapterKind: slot === 'Background Check' ? 'Demo' : 'Manual' });
        }
        const before = await slotStatuses(orgApi);
        const cases = [
            { slot: 'Background Check', adapterKind: 'Flow', adapterName: '' },
            { slot: 'Payment', adapterKind: 'Apex', adapterName: '' },
            { slot: 'Coffee', adapterKind: 'Manual', adapterName: '' },
            { slot: 'Stipend', adapterKind: 'Telepathy', adapterName: '' }
        ];
        for (const input of cases) {
            const response = await consoleCall(orgApi, 'configureSlot', { input: { ...input, giveUrl: null } });
            await expectRefused(response, 'PW_Error_Validation');
        }
        const after = await slotStatuses(orgApi);
        for (const slot of ['Background Check', 'Payment', 'Stipend'] as const) {
            expect(after.get(slot)?.adapterKind).toBe(before.get(slot)?.adapterKind);
        }
    });

    test(
        'Send a test request through a slot and report whether a result came back @card:PRV-001',
        { tag: '@api' },
        async ({ orgApi }) => {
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
            // (The published event itself is not read here: that needs a streaming client. The Apex tests check it.)
            await aloneWithTheSlots(async () => {
                await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Demo' });
                const checksBefore = await count(orgApi, 'PW_Background_Check__c', 'Id != null');
                const sentFrom = Date.now();
                const status = await consoleOk<SlotStatus>(orgApi, 'sendTestRequest', { slot: 'Background Check' });
                expect(status.slot).toBe('Background Check');
                expect(status.ready).toBe(true);
                expect(Math.abs(new Date(status.lastTestAt ?? 0).getTime() - sentFrom)).toBeLessThan(5 * 60_000);
                expect(await count(orgApi, 'PW_Background_Check__c', 'Id != null')).toBe(checksBefore);
                expect(
                    await count(
                        orgApi,
                        'PW_Background_Check__c',
                        `LastModifiedDate >= ${new Date(sentFrom - 1000).toISOString().replace(/\.\d{3}Z$/, 'Z')}`
                    )
                ).toBe(0);
            });
        }
    );

    test.fixme(
        "Send test request is refused: This provider isn't set up yet. Finish the Plug in a provider steps @card:PRV-001",
        { tag: '@api' },
        async () => {
            // Not built yet: needs a setup helper that deploys a Provider Adapter row naming a class that no longer
            // exists. configureSlot refuses that name, so no card operation can make this state.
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

    test('Store gifts from the donation slot @card:PRV-001', { tag: '@api' }, async ({ orgApi }) => {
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
        const [ava] = await volunteers(orgApi, 1);
        const reference = `DEMO-GIFT-${RUN}-1`;
        const [result] = await invoke<RecordResult>(orgApi, 'PW_RecordGiftAction', [gift(ava.Id, reference)]);
        expect(result.success).toBe(true);
        const rows = await query<Gift>(
            orgApi,
            `SELECT PW_Contact__c, PW_Amount__c, PW_Gift_Date__c, PW_Status__c, PW_Provider_Ref__c FROM PW_Gift__c WHERE PW_Provider_Ref__c = '${reference}'`
        );
        expect(rows).toHaveLength(1);
        expect(rows[0]).toMatchObject({
            PW_Contact__c: ava.Id,
            PW_Amount__c: 50,
            PW_Gift_Date__c: day(),
            PW_Status__c: 'Received',
            PW_Provider_Ref__c: reference
        });
    });

    test('Record gifts is refused for a gift already recorded @card:PRV-001', { tag: '@api' }, async ({ orgApi }) => {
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
        const [ava] = await volunteers(orgApi, 1);
        const reference = `DEMO-GIFT-${RUN}-2`;
        const [first] = await invoke<RecordResult>(orgApi, 'PW_RecordGiftAction', [gift(ava.Id, reference)]);
        expect(first.success).toBe(true);
        const [again] = await invoke<RecordResult>(orgApi, 'PW_RecordGiftAction', [gift(ava.Id, reference)]);
        expect(again).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Replayed_Result' });
        expect(
            await count(orgApi, 'PW_Gift__c', `PW_Contact__c = '${ava.Id}' AND PW_Provider_Ref__c = '${reference}'`)
        ).toBe(1);
    });

    test.fixme('Record gifts is refused for more than 200 gifts @card:PRV-001', { tag: '@api' }, async () => {
        // Not reachable from a script: recordGifts is exposed only through PW_RecordGiftAction, which hands
        // the service 200 gifts at a time, so a call of 201 is split, not refused. PW_ProviderSlotsSlotsServiceTest
        // checks the refusal in Apex. Reported to the conductor as a scenario to reword.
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

    test('Store 200 gifts in one call @card:PRV-001', { tag: '@api' }, async ({ orgApi }) => {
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
        // (The 2 SOQL, 1 DML, and 1000 ms budget is checked by the Apex bulk test, which can read the limits.)
        // The regression sample data holds 20 active volunteers, so the 200 gifts go round them 10 times;
        // each gift still has its own providerReference.
        const people = await volunteers(orgApi, 20);
        const results = await invoke<RecordResult>(
            orgApi,
            'PW_RecordGiftAction',
            Array.from({ length: 200 }, (_, i) => gift(people[i % 20].Id, `DEMO-GIFT-${RUN}-B${i}`, 10))
        );
        expect(results.filter((row) => row.success)).toHaveLength(200);
        expect(await count(orgApi, 'PW_Gift__c', `PW_Provider_Ref__c LIKE 'DEMO-GIFT-${RUN}-B%'`)).toBe(200);
    });

    test(
        "The org's donation link for the Give button, or none when the slot is off @card:PRV-001",
        { tag: '@api' },
        async ({ orgApi, guest }) => {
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
            const giveUrl = 'https://give.example.org/riverside';
            await useAdapter(orgApi, { slot: 'Donation', adapterKind: 'Demo', giveUrl });
            try {
                // The guest fixture posts to the portal site with no session, as the real site guest.
                const response = await guest.post('provider-slots/getGiveLink');
                expect(response.status()).toBe(200);
                expect(await response.json()).toBe(giveUrl);
            } finally {
                await useAdapter(orgApi, { slot: 'Donation', adapterKind: 'Manual', giveUrl: null });
            }
        }
    );

    test.fixme('The Give link is empty when the donation slot is off @card:PRV-001', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper that turns off every adapter in the Donations slot. configureSlot
        // always leaves one adapter active (choosing Manual saves the Manual one), so no card operation can.
        // The guest helper (PLT-012) is here; the scenario above already reads the link as the site guest.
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
