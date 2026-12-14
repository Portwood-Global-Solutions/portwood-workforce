// Regression script for PRV-005 (API, through the Apex REST resources): Connect a background check or payment provider.
// Skeleton written by tools/generators/regression from the @card:PRV-005 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { expect, test } from '../../lib/fixtures.ts';
import { SLOTS, aloneWithTheSlots, consoleOk, query, slotStatuses, useAdapter, type SlotStatus } from './prvSupport.ts';

// Filled in by PRV-010: the API half of the Providers screen's scenarios. The screen half is in
// ui/prv/PRV-005.spec.ts. The published Provider Request events are not read here (that needs a streaming
// client); the Apex tests check them, and sendTestRequest answers only after its event is published.

test.describe('PRV-005 Connect a background check or payment provider', () => {
    test.describe.configure({ mode: 'serial' });

    test(
        'An admin picks an adapter and the test request is answered @card:PRV-005',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Adrian Admin" is signed in to the Console
            // When "Adrian Admin" opens the Console at "#/provider-slots", opens the Background Checks slot, picks the "Demo" adapter, clicks the blue button on the review step, and clicks Send a test request
            // Then the slot shows as ready, in words and with an icon, with the time of the last test
            // And a "Provider Request" event (PW_Provider_Request__e) with Slot "Background Check" and Action "Test" was published
            // And ProviderSlots.getSlotStatuses shows the Background Checks slot on the Demo adapter
            await aloneWithTheSlots(async () => {
                await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Manual' });
                await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Demo' });
                const status = await consoleOk<SlotStatus>(orgApi, 'sendTestRequest', { slot: 'Background Check' });
                expect(status).toMatchObject({ slot: 'Background Check', adapterKind: 'Demo', ready: true });
                expect(status.lastTestAt).toBeTruthy();
                expect((await slotStatuses(orgApi)).get('Background Check')).toMatchObject({
                    adapterKind: 'Demo',
                    ready: true
                });
            });
        }
    );

    test.fixme('A slot with no adapter stays off @card:PRV-005', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper that turns off every adapter in the Payments slot. configureSlot
        // always leaves one adapter active (choosing Manual saves the Manual one), so no card operation can.
        // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Payments slot has no active adapter
        // When "Adrian Admin" opens the Console at "#/provider-slots"
        // Then the Payments slot shows as off, in words and with an icon, with a link to the Plug in a provider steps
        // And ProviderSlots.getSlotStatuses returns the Payments slot with ready false and a reasonKey
    });

    test('No slot makes an outside call from Portwood @card:PRV-005', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And every slot uses the "Demo" adapter
        // When "Adrian Admin" opens the Console at "#/provider-slots" and sends a test request through each of the four slots
        // Then each slot shows the test as answered
        // And no Apex callout, Named Credential, or Remote Site Setting was used
        // And the browser made no request to any host other than the org
        await aloneWithTheSlots(async () => {
            for (const slot of SLOTS) {
                await useAdapter(orgApi, { slot, adapterKind: 'Demo' });
            }
            for (const slot of SLOTS) {
                const status = await consoleOk<SlotStatus>(orgApi, 'sendTestRequest', { slot });
                expect(status, slot).toMatchObject({ slot, ready: true });
                expect(status.lastTestAt, slot).toBeTruthy();
            }
            // No Named Credential or Remote Site Setting is in the org.
            expect(await query(orgApi, 'SELECT Id FROM NamedCredential')).toEqual([]);
            const remote = await orgApi.request.get(`/services/data/v${orgApi.apiVersion}/tooling/query`, {
                params: { q: 'SELECT Id FROM RemoteProxy' }
            });
            expect(remote.status()).toBe(200);
            expect(((await remote.json()) as { size: number }).size).toBe(0);
            // Put the slots back on Manual for the scripts that follow.
            for (const slot of SLOTS) {
                await useAdapter(orgApi, { slot, adapterKind: 'Manual' });
            }
        });
    });
});
