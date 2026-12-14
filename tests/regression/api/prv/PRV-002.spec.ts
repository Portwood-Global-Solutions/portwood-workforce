// Regression script for PRV-002 (API, through the Apex REST resources): Provider slots service: checks.
// Skeleton written by tools/generators/regression from the @card:PRV-002 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import {
    RUN,
    check,
    checksWithStatus,
    consentedPeople,
    consoleCall,
    consoleOk,
    count,
    day,
    expectNotAuthorized,
    expectRefused,
    missingId,
    myUserId,
    orderChecks,
    peopleWithoutChecks,
    recordCheckResults,
    requestedChecks,
    tryInvoke,
    useAdapter,
    waitForMessage,
    type CheckView,
    type RecordResult
} from './prvSupport.ts';

// Filled in by PRV-010. The scripts run as the org's admin (the runner's CLI user), who holds the
// Safety Officer's rights, so "Sam Safety" below is that admin. Provider answers go through the Record
// Background Check Result action, as an adapter's Flow would. People who consented come from the
// sample data; each check a test opens is closed again with a result, so the next test can order one.
// A test.fixme left here names the helper it waits for. PLT-012's asPersona and guest fixtures fill in
// the user-mode and web-endpoint scenarios.

test.describe('PRV-002 Provider slots service: checks', () => {
    test.describe.configure({ mode: 'serial' });

    test.beforeEach(async ({ orgApi }) => {
        // And the Background Checks slot uses the "Demo" adapter
        await useAdapter(orgApi, { slot: 'Background Check', adapterKind: 'Demo' });
    });

    test.fixme(
        'Start checks; volunteers without consent get the consent form first @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Not runnable yet: seed has no consented checks; SET-017 consent step (A58). Authorized On is system-managed, so the generated plan leaves it blank.
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // And a volunteer "Ben Ortiz" with a signed background check Authorization Form
            // And "Ava Reed" has not signed a background check Authorization Form
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with:
            //   """json
            //   { "request": { "contactIds": ["{Contact Ben Ortiz}", "{Contact Ava Reed}"], "packageName": "Standard County" } }
            //   """
            // Then the call returns 2 ProviderRequestResults
            // And "Ben Ortiz" has a Background Check (PW_Background_Check__c) with Status "Requested", Check Package "Standard County", and Requested On now
            // And a "Provider Request" event (PW_Provider_Request__e) is published for "Ben Ortiz"'s Background Check with Slot "Background Check" and a Correlation ID equal to its requestKey
            // And "Ava Reed" has a Background Check with Status "Consent Needed" and no Provider Request event was published for it
            // And a Message is logged for "Ava Reed" with a link to the consent form
            // (The published events are not read here: that needs a streaming client. The Apex tests check them;
            // "published" on each result is the service's own word that the event went out.)
            const [ben] = await consentedPeople(orgApi, 1);
            const [ava] = await peopleWithoutChecks(orgApi, 1);
            const asked = Date.now();
            const results = await orderChecks(orgApi, [ben, ava]);
            expect(results).toHaveLength(2);
            expect(results[0]).toMatchObject({ slot: 'Background Check', published: true });
            const bens = await check(orgApi, results[0].recordId);
            expect(bens).toMatchObject({
                PW_Contact__c: ben,
                PW_Status__c: 'Requested',
                PW_Package_Name__c: 'Standard County'
            });
            expect(bens.PW_Request_Id__c).toBe(results[0].requestKey);
            expect(Math.abs(new Date(bens.PW_Requested_On__c ?? 0).getTime() - asked)).toBeLessThan(5 * 60_000);
            expect(results[1]).toMatchObject({ action: 'Consent', published: false });
            const avas = await check(orgApi, results[1].recordId);
            expect(avas).toMatchObject({ PW_Contact__c: ava, PW_Status__c: 'Consent Needed', PW_Request_Id__c: null });
            await waitForMessage(orgApi, ava, 'PW_Check_Consent_Request', avas.Id);
            // Close Ben's check so the next test can order one for him.
            await recordCheckResults(orgApi, [
                {
                    checkId: bens.Id,
                    requestKey: bens.PW_Request_Id__c as string,
                    status: 'Clear',
                    completedOn: day(),
                    providerReference: `DEMO-BC-${RUN}-S1`
                }
            ]);
        }
    );

    test(
        'Request background checks is refused for more than 200 people @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks with 201 contactIds and packageName "Standard County"
            // Then the call is refused with "PW_Error_Too_Many"
            // And no Background Check is saved
            const [someone] = await peopleWithoutChecks(orgApi, 1);
            const before = await count(orgApi, 'PW_Background_Check__c', 'Id != null');
            const response = await consoleCall(orgApi, 'requestBackgroundChecks', {
                request: { contactIds: Array.from({ length: 201 }, () => someone), packageName: 'Standard County' }
            });
            await expectRefused(response, 'PW_Error_Too_Many');
            expect(await count(orgApi, 'PW_Background_Check__c', 'Id != null')).toBe(before);
        }
    );

    test.fixme(
        'Request background checks is refused when the slot is not ready @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Not built yet: needs a setup helper that deploys a Provider Adapter row naming a Flow that no longer
            // exists. configureSlot refuses that name, so no card operation can make this state.
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Flow" adapter with a Flow name that no longer exists
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
            // Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
            // And no Provider Request event is published
        }
    );

    test(
        'Request background checks runs in user mode @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.requestBackgroundChecks @negative @security
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And a staff user "Una Unlisted" with no Portwood permission set
            // When "Una Unlisted" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" with packageName "Standard County"
            // Then the call is refused
            // And no Background Check is saved
            const [ben] = await consentedPeople(orgApi, 1);
            const before = await count(orgApi, 'PW_Background_Check__c', `PW_Contact__c = '${ben}'`);
            const una = await asPersona('Una Unlisted');
            const response = await una.api.request.post(apexRest('console/provider-slots/requestBackgroundChecks'), {
                data: { request: { contactIds: [ben], packageName: 'Standard County' } }
            });
            // Una holds no Portwood permission set, so the call is refused (the resource or the service says no).
            expect(response.status()).toBeGreaterThanOrEqual(400);
            expect(await response.text()).not.toMatch(/"requestKey"/);
            expect(await count(orgApi, 'PW_Background_Check__c', `PW_Contact__c = '${ben}'`)).toBe(before);
        }
    );

    test(
        'Store background check results from Flow or an adapter @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // When the Demo adapter answers through the Record Background Check Result action (PW_RecordBackgroundCheckResultAction) with:
            //   """json
            //   { "results": [ { "requestKey": "{request key 1}", "checkId": "{Background Check BC-1}", "status": "Clear", "completedOn": "{today}", "expiresOn": "{2 years from today}", "providerReference": "DEMO-BC-0001" } ] }
            //   """
            // Then the call returns 1 RecordResult with success true
            // And Background Check "BC-1" has:
            //   | field                                   | value              |
            //   | Status (PW_Status__c)                   | Clear              |
            //   | Completed On (PW_Completed_On__c)       | today              |
            //   | Expires On (PW_Expires_On__c)           | 2 years from today |
            //   | Provider Reference (PW_Provider_Ref__c) | DEMO-BC-0001       |
            // And Background Check "BC-1" keeps only its status, dates, Provider Reference, and Request ID from the provider, and has no field for a report or its summary
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await requestedChecks(orgApi, [ben]);
            const reference = `DEMO-BC-${RUN}-1`;
            const expires = day(730);
            const [result] = await recordCheckResults(orgApi, [
                { ...bc1, status: 'Clear', completedOn: day(), expiresOn: expires, providerReference: reference }
            ]);
            expect(result).toMatchObject({ success: true, recordId: bc1.checkId });
            const row = await check(orgApi, bc1.checkId);
            expect(row).toMatchObject({
                PW_Status__c: 'Clear',
                PW_Expires_On__c: expires,
                PW_Provider_Ref__c: reference,
                PW_Request_Id__c: bc1.requestKey
            });
            // Completed On is a date and time; the action stores the given day.
            expect(row.PW_Completed_On__c?.slice(0, 10)).toBe(day());
            // The object has no field for a report or its summary.
            const describe = await orgApi.request.get(
                `/services/data/v${orgApi.apiVersion}/sobjects/PW_Background_Check__c/describe`
            );
            const names = ((await describe.json()) as { fields: Array<{ name: string }> }).fields.map(
                (field) => field.name
            );
            expect(names.filter((name) => /report|summary|finding/i.test(name))).toEqual([]);
        }
    );

    test('There is no web endpoint for provider results @card:PRV-002', { tag: '@api' }, async ({ orgApi, guest }) => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @negative @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
        // When a visitor with no session posts a Clear result for "BC-1" to portwood/v1/provider-slots/recordBackgroundCheckResults
        // Then the answer is HTTP 404
        // And Background Check "BC-1" still has Status "Requested"
        // And no Portwood Settings field or Provider Adapter field holds a shared secret
        const [ben] = await consentedPeople(orgApi, 1);
        const [bc1] = await requestedChecks(orgApi, [ben]);
        const result = { ...bc1, status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-W` };
        const response = await guest.post('provider-slots/recordBackgroundCheckResults', { results: [result] });
        expect(response.status()).toBe(404);
        expect((await check(orgApi, bc1.checkId)).PW_Status__c).toBe('Requested');
        // No settings or adapter field holds a shared secret.
        for (const object of ['PW_Settings__mdt', 'PW_Provider_Adapter__mdt']) {
            const describe = await orgApi.request.get(
                `/services/data/v${orgApi.apiVersion}/sobjects/${object}/describe`
            );
            expect(describe.status(), object).toBe(200);
            const names = ((await describe.json()) as { fields: Array<{ name: string }> }).fields.map((f) => f.name);
            expect(
                names.filter((name) => /secret|password|token|api_?key|signing/i.test(name)),
                object
            ).toEqual([]);
        }
        // Close the check, so the next test can order one for the same person.
        const [closed] = await recordCheckResults(orgApi, [result]);
        expect(closed.success).toBe(true);
    });

    test(
        "Record background check results is refused: That result doesn't match any request Portwood sent @card:PRV-002",
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Requested" and requestKey "{request key 1}"
            // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-1" and requestKey "not-a-real-request"
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Unknown_Request"
            // And Background Check "BC-1" still has Status "Requested"
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await requestedChecks(orgApi, [ben]);
            const [result] = await recordCheckResults(orgApi, [
                {
                    checkId: bc1.checkId,
                    requestKey: 'not-a-real-request',
                    status: 'Clear',
                    completedOn: day(),
                    providerReference: `DEMO-BC-${RUN}-U`
                }
            ]);
            expect(result).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Unknown_Request' });
            expect((await check(orgApi, bc1.checkId)).PW_Status__c).toBe('Requested');
            // Close the check so the next test can order one.
            await recordCheckResults(orgApi, [
                { ...bc1, status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-U2` }
            ]);
        }
    );

    test(
        'Record background check results is refused: That result was already recorded @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with requestKey "{request key 1}" whose Clear result with Provider Reference "DEMO-BC-0001" was already recorded
            // When the system calls ProviderSlots.recordBackgroundCheckResults with the same result again
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Replayed_Result"
            // And Background Check "BC-1" is unchanged
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await requestedChecks(orgApi, [ben]);
            const result = { ...bc1, status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-R` };
            const [first] = await recordCheckResults(orgApi, [result]);
            expect(first.success).toBe(true);
            const before = await check(orgApi, bc1.checkId);
            const [again] = await recordCheckResults(orgApi, [result]);
            expect(again).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Replayed_Result' });
            expect(await check(orgApi, bc1.checkId)).toEqual(before);
        }
    );

    test.fixme(
        'Record background check results is refused when consent is missing @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Not built yet: needs a setup helper for a Consent Needed check that carries a request key. Portwood sends
            // no request for a check without consent, so no card operation makes one.
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ava Reed" has a Background Check "BC-2" with Status "Consent Needed" and requestKey "{request key 2}"
            // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for "BC-2" and requestKey "{request key 2}"
            // Then the RecordResult has success false and errorKey "PW_Error_Prv_Consent_Missing"
            // And Background Check "BC-2" still has Status "Consent Needed"
        }
    );

    test('One bad result does not stop the others @card:PRV-002', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 3 Background Checks with Status "Requested" and known requestKeys
        // When the system calls ProviderSlots.recordBackgroundCheckResults with Clear results for all 3, the second with an unknown requestKey
        // Then the call returns 3 RecordResults: success, failure with "PW_Error_Prv_Unknown_Request", success
        // And the first and third Background Checks have Status "Clear"
        const people = await consentedPeople(orgApi, 3);
        const checks = await requestedChecks(orgApi, people);
        const results = await recordCheckResults(
            orgApi,
            checks.map((row, i) => ({
                ...row,
                requestKey: i === 1 ? `unknown-${RUN}` : row.requestKey,
                status: 'Clear',
                completedOn: day(),
                providerReference: `DEMO-BC-${RUN}-M${i}`
            }))
        );
        expect(results.map((row) => [row.success, row.errorKey])).toEqual([
            [true, null],
            [false, 'PW_Error_Prv_Unknown_Request'],
            [true, null]
        ]);
        expect((await check(orgApi, checks[0].checkId)).PW_Status__c).toBe('Clear');
        expect((await check(orgApi, checks[1].checkId)).PW_Status__c).toBe('Requested');
        expect((await check(orgApi, checks[2].checkId)).PW_Status__c).toBe('Clear');
        // Close the second check so the next test can order one.
        await recordCheckResults(orgApi, [
            { ...checks[1], status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-M9` }
        ]);
    });

    test.fixme(
        'Record background check results is refused for more than 200 results @card:PRV-002',
        { tag: '@api' },
        async () => {
            // Not reachable from a script: results come in only through PW_RecordBackgroundCheckResultAction, which
            // hands the service 200 at a time, so 201 results are split, not refused. PW_ProviderSlotsChecksServiceTest
            // checks the refusal in Apex. Reported to the conductor as a scenario to reword.
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When the system calls ProviderSlots.recordBackgroundCheckResults with 201 results
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('Store 200 background check results in one call @card:PRV-002', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for 200 checks. The regression sample data has 20 active volunteers
        // and a handful of consented people, and a person can have only one check out at a time.
        // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Background Checks with Status "Requested" and known requestKeys
        // When the system calls ProviderSlots.recordBackgroundCheckResults with a Clear result for each
        // Then the call returns 200 RecordResults with success true
        // And the call uses at most 2 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test(
        'Checks for the Safety Officer, the ones needing review first @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And these Background Checks:
            //   | Person    | Status       |
            //   | Ava Reed  | Clear        |
            //   | Ben Ortiz | Needs Review |
            //   | Cy Lane   | In Progress  |
            // When "Sam Safety" calls ProviderSlots.listBackgroundChecks with:
            //   """json
            //   { "statuses": [] }
            //   """
            // Then the call returns 3 BackgroundCheckViews
            // And the first BackgroundCheckView is "Ben Ortiz" with status "Needs Review"
            const people = await consentedPeople(orgApi, 1);
            await checksWithStatus(orgApi, people, 'Needs Review', 'L');
            const views = await consoleOk<CheckView[]>(orgApi, 'listBackgroundChecks', { statuses: [] });
            expect(views).toHaveLength(await count(orgApi, 'PW_Background_Check__c', 'Id != null'));
            expect(views[0].status).toBe('Needs Review');
            const firstOther = views.findIndex((view) => view.status !== 'Needs Review');
            expect(views.slice(firstOther).some((view) => view.status === 'Needs Review')).toBe(false);
        }
    );

    test.fixme('List 200 background checks in one call @card:PRV-002', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for 200 checks. The regression sample data has 20 active volunteers
        // and a handful of consented people, and a person can have only one check out at a time.
        // Tags: @card:PRV-002 @api @op:ProviderSlots.listBackgroundChecks @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Background Checks with mixed Status
        // When "Sam Safety" calls ProviderSlots.listBackgroundChecks with no status filter
        // Then the call returns 200 BackgroundCheckViews with every "Needs Review" check before the others
        // And the call uses at most 1 SOQL query, 0 DML statements, and 500 ms of CPU
    });

    test(
        'The Safety Officer clears a check or starts the adverse-action steps with their waiting period @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with:
            //   """json
            //   { "review": { "checkId": "{Background Check BC-1}", "outcome": "Pre-Adverse Notice", "note": "Record from another county needs a second look." } }
            //   """
            // Then the call succeeds and returns a BackgroundCheckView with noticeSentOn today and nextStepDue 5 days from today (Days to Wait After Notice)
            // And Background Check "BC-1" has Status "Needs Review", Pre-Adverse Notice Sent On (PW_Notice_Sent_On__c) today, Reviewed By "Sam Safety", and Decision Note "Record from another county needs a second look."
            // And a Message with template PW_Check_Pre_Adverse_Notice is logged for "Ben Ortiz" with Related Record ID set to "BC-1"
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await checksWithStatus(orgApi, [ben], 'Needs Review', 'P');
            const note = 'Record from another county needs a second look.';
            const view = await consoleOk<CheckView>(orgApi, 'reviewBackgroundCheck', {
                review: { checkId: bc1.checkId, outcome: 'Pre-Adverse Notice', note }
            });
            // Days to Wait After Notice is 5 in the default Portwood Settings.
            expect(view).toMatchObject({ checkId: bc1.checkId, noticeSentOn: day(), nextStepDue: day(5) });
            const row = await check(orgApi, bc1.checkId);
            expect(row).toMatchObject({
                PW_Status__c: 'Needs Review',
                PW_Decision_Note__c: note,
                PW_Reviewed_By__c: await myUserId(orgApi)
            });
            expect(row.PW_Notice_Sent_On__c?.slice(0, 10)).toBe(day());
            await waitForMessage(orgApi, ben, 'PW_Check_Pre_Adverse_Notice', bc1.checkId);
        }
    );

    test('The Safety Officer clears a check that needed review @card:PRV-002', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Clear" for "BC-1"
        // Then Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
        const [ben] = await consentedPeople(orgApi, 1);
        const [bc1] = await checksWithStatus(orgApi, [ben], 'Needs Review', 'C');
        await consoleOk<CheckView>(orgApi, 'reviewBackgroundCheck', {
            review: { checkId: bc1.checkId, outcome: 'Clear', note: null }
        });
        expect(await check(orgApi, bc1.checkId)).toMatchObject({
            PW_Status__c: 'Clear',
            PW_Reviewed_By__c: await myUserId(orgApi)
        });
    });

    test(
        'Adverse action is refused before the waiting period ends @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ben Ortiz" has a Background Check "BC-1" whose pre-adverse notice was sent today
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with outcome "Adverse Action" for "BC-1"
            // Then the call is refused with "PW_Error_Prv_Waiting_Period"
            // And Background Check "BC-1" keeps its Status
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await checksWithStatus(orgApi, [ben], 'Needs Review', 'A');
            await consoleOk<CheckView>(orgApi, 'reviewBackgroundCheck', {
                review: { checkId: bc1.checkId, outcome: 'Pre-Adverse Notice', note: 'Sent the notice today.' }
            });
            const response = await consoleCall(orgApi, 'reviewBackgroundCheck', {
                review: { checkId: bc1.checkId, outcome: 'Adverse Action', note: 'Final decision.' }
            });
            await expectRefused(response, 'PW_Error_Prv_Waiting_Period');
            expect((await check(orgApi, bc1.checkId)).PW_Status__c).toBe('Needs Review');
        }
    );

    test(
        'Review background check is refused for an Id that is not a check @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.reviewBackgroundCheck @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck with the Id of a deleted Background Check and outcome "Clear"
            // Then the call is refused with "PW_Error_Not_Found"
            // No card operation deletes a check, so the Id is one shaped like a check's that no check has.
            const response = await consoleCall(orgApi, 'reviewBackgroundCheck', {
                review: { checkId: await missingId(orgApi, 'PW_Background_Check__c'), outcome: 'Clear', note: null }
            });
            await expectRefused(response, 'PW_Error_Not_Found', 404);
        }
    );

    test(
        'A background check result needs the provider intake permission and an allowed status change @card:PRV-002',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PRV-002 @api @op:ProviderSlots.recordBackgroundCheckResults @negative @security
            // Given "Ben Ortiz" has a Background Check "BC-1" with Status "Clear" and requestKey "{request key 1}"
            // And a Flow runs the Record Background Check Result action as a user without the custom permission PW_Provider_Intake
            // When it sends a result for "{request key 1}" with status "Clear"
            // Then the result fails with "PW_Error_Not_Authorized" before any query
            // When the same result is sent by a user who holds PW_Provider_Intake, with status "Requested"
            // Then that result fails with "PW_Error_Prv_Bad_Status_Change"
            // And Background Check "BC-1" still has Status "Clear"
            const [ben] = await consentedPeople(orgApi, 1);
            const [bc1] = await requestedChecks(orgApi, [ben]);
            const [cleared] = await recordCheckResults(orgApi, [
                { ...bc1, status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-P` }
            ]);
            expect(cleared.success).toBe(true);
            // Casey Coordinator holds no PW_Provider_Intake.
            const casey = await asPersona('Casey Coordinator');
            expectNotAuthorized(
                await tryInvoke<RecordResult>(casey.api, 'PW_RecordBackgroundCheckResultAction', [
                    { ...bc1, status: 'Clear', completedOn: day(), providerReference: `DEMO-BC-${RUN}-P2` }
                ])
            );
            // The runner's admin holds it; a Clear check cannot go back to Requested.
            const [backwards] = await recordCheckResults(orgApi, [
                { ...bc1, status: 'Requested', providerReference: `DEMO-BC-${RUN}-P3` }
            ]);
            expect(backwards).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Bad_Status_Change' });
            expect((await check(orgApi, bc1.checkId)).PW_Status__c).toBe('Clear');
        }
    );
});
