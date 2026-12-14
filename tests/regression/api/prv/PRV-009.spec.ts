// Regression script for PRV-009 (API, through the Apex REST resources): Review a background check result.
// Skeleton written by tools/generators/regression from the @card:PRV-009 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { expect, test } from '../../lib/fixtures.ts';
import {
    check,
    checksWithStatus,
    consentedPeople,
    consoleCall,
    consoleOk,
    expectRefused,
    myUserId,
    useAdapter,
    type CheckView
} from './prvSupport.ts';

// Filled in by PRV-010: the API half of the review card's scenarios, through the same
// reviewBackgroundCheck operation the card calls. The admin the scripts run as holds the Safety
// Officer's rights, so "Sam Safety" below is that admin. The screen half is in ui/prv/PRV-009.spec.ts.

test.describe('PRV-009 Review a background check result', () => {
    test.describe.configure({ mode: 'serial' });

    test.beforeEach(async ({ orgApi }) => {
        await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Demo' });
    });

    test.fixme('A reviewer clears a result @card:PRV-009', { tag: '@api' }, async ({ orgApi }) => {
        // Not runnable yet: seed has no consented checks; SET-017 consent step (A58). Authorized On is system-managed, so the generated plan leaves it blank.
        // Tags: @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Background Check "BC-1" from the Background Checks list view, picks Clear in the review card, and clicks the blue button
        // Then the card shows "Clear" with today's date
        // And Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
        const [ben] = await consentedPeople(orgApi, 1);
        const [bc1] = await checksWithStatus(orgApi, [ben], 'Needs Review', 'R9C');
        const view = await consoleOk<CheckView>(orgApi, 'reviewBackgroundCheck', {
            review: { checkId: bc1.checkId, outcome: 'Clear', note: null }
        });
        expect(view.status).toBe('Clear');
        expect(await check(orgApi, bc1.checkId)).toMatchObject({
            PW_Status__c: 'Clear',
            PW_Reviewed_By__c: await myUserId(orgApi)
        });
    });

    test('Not cleared needs a reason @card:PRV-009', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Background Check "BC-1", picks Not cleared, leaves the reason blank, and clicks the blue button
        // Then the card asks for a reason in plain words next to the reason box
        // And Background Check "BC-1" still has Status "Needs Review"
        // The card sends Not cleared as a Pre-Adverse Notice (no notice yet), which needs a note.
        const [ben] = await consentedPeople(orgApi, 1);
        const [bc1] = await checksWithStatus(orgApi, [ben], 'Needs Review', 'R9N');
        const response = await consoleCall(orgApi, 'reviewBackgroundCheck', {
            review: { checkId: bc1.checkId, outcome: 'Pre-Adverse Notice', note: null }
        });
        await expectRefused(response, 'PW_Error_Validation');
        expect(await check(orgApi, bc1.checkId)).toMatchObject({
            PW_Status__c: 'Needs Review',
            PW_Notice_Sent_On__c: null
        });
    });
});
