// Regression script for PRV-011 (API, through the Apex REST resources): Provider slots service: gift intake needs the intake permission.
// Skeleton written by tools/generators/regression from the @card:PRV-011 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { expect, test } from '../../lib/fixtures.ts';
import {
    RUN,
    count,
    day,
    expectNotAuthorized,
    invoke,
    tryInvoke,
    volunteers,
    type RecordResult
} from './prvSupport.ts';

test.describe('PRV-011 Provider slots service: gift intake needs the intake permission', () => {
    test(
        'A gift needs the provider intake permission @card:PRV-011',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PRV-011 @api @op:ProviderSlots.recordGifts @negative @security
            // Given neither NPSP nor Nonprofit Cloud is installed, and the donation slot is set up
            // When a user without PW_Provider_Intake records a gift of 20.00 for "Ava Reed"
            // Then the result fails with "PW_Error_Not_Authorized" and no Gift is saved
            // And the same gift from a user who holds PW_Provider_Intake is saved
            const [ava] = await volunteers(orgApi, 1);
            const reference = `DEMO-GIFT-${RUN}-INTAKE`;
            const gift = { contactId: ava.Id, amount: 20, giftDate: day(), providerReference: reference };
            // Casey Coordinator holds no PW_Provider_Intake; only admins and the adapter's user do.
            const casey = await asPersona('Casey Coordinator');
            expectNotAuthorized(await tryInvoke<RecordResult>(casey.api, 'PW_RecordGiftAction', [gift]));
            expect(await count(orgApi, 'PW_Gift__c', `PW_Provider_Ref__c = '${reference}'`)).toBe(0);
            // The runner's admin holds PW_Provider_Intake through PW_Admin.
            const [saved] = await invoke<RecordResult>(orgApi, 'PW_RecordGiftAction', [gift]);
            expect(saved.success).toBe(true);
            expect(await count(orgApi, 'PW_Gift__c', `PW_Provider_Ref__c = '${reference}' AND PW_Amount__c = 20`)).toBe(
                1
            );
        }
    );
});
