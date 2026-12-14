// Regression script for PRV-015 (API, through the Apex REST resources): Background checks: only Portwood code sets status, consent, and dates.
// Skeleton written by tools/generators/regression from the @card:PRV-015 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who stands in for "Sam Safety": the guard refuses a
// direct change from a safety officer and an admin alike, and both may call the Checks operations.
// Every check, person, and message comes from the sample data or from the operations under test.

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const SLOT = 'Background Check';
const NEW_PACKAGE = 'Driving Record';
const CONSENT_TEMPLATE = 'PW_Check_Consent_Request';
const NOTICE_TEMPLATE = 'PW_Check_Pre_Adverse_Notice';
/** PW_Error_Prv_Portwood_Only in English (score/labels/errors-provider-slots.yaml). */
const PORTWOOD_ONLY = 'Only Portwood can change this. Use the Portwood screens instead.';
/** The fields no permission set may edit (systemManaged in the score). */
const SYSTEM_MANAGED = [
    'PW_Consent_Given_On__c',
    'PW_Consent_Waiver__c',
    'PW_Package_Name__c',
    'PW_Requested_On__c',
    'PW_Completed_On__c',
    'PW_Expires_On__c'
];

interface SlotStatus {
    slot: string;
    adapterKind: string;
}

interface CheckRow {
    Id: string;
    PW_Contact__c: string;
    PW_Status__c: string;
    PW_Package_Name__c: string | null;
    PW_Notice_Sent_On__c: string | null;
}

interface RequestResult {
    recordId: string;
    action: string;
    published: boolean;
}

interface CheckView {
    checkId: string;
    status: string;
    noticeSentOn: string | null;
}

interface RestError {
    labelKey: string;
}

interface SaveError {
    errorCode: string;
    message: string;
}

const CHECK_FIELDS = 'Id, PW_Contact__c, PW_Status__c, PW_Package_Name__c, PW_Notice_Sent_On__c';

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

async function count(api: OrgApi, soql: string): Promise<number> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    expect(response.status(), 'count answered').toBe(200);
    return ((await response.json()) as { totalSize: number }).totalSize;
}

function consoleCall(api: OrgApi, operation: string, body: object = {}): Promise<APIResponse> {
    return api.request.post(apexRest(`console/provider-slots/${operation}`), { data: body });
}

async function consoleOk<T>(api: OrgApi, operation: string, body: object = {}): Promise<T> {
    const response = await consoleCall(api, operation, body);
    const text = await response.text();
    expect(response.status(), `${operation} answered: ${text.slice(0, 400)}`).toBe(200);
    return JSON.parse(text) as T;
}

/** Picks the Demo adapter for a slot with configureSlot and waits for the metadata deployment. */
async function useDemo(api: OrgApi, slot: string): Promise<void> {
    const kindOf = async () =>
        (await consoleOk<SlotStatus[]>(api, 'getSlotStatuses')).find((row) => row.slot === slot)?.adapterKind;
    if ((await kindOf()) === 'Demo') {
        return;
    }
    await consoleOk(api, 'configureSlot', { input: { slot, adapterKind: 'Demo', adapterName: null, giveUrl: null } });
    await expect.poll(kindOf, { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }).toBe('Demo');
}

/** Saves a check straight to the record through the REST sObject API, as a person would by hand. */
function saveByHand(api: OrgApi, fields: object, checkId?: string): Promise<APIResponse> {
    const base = `/services/data/v${api.apiVersion}/sobjects/PW_Background_Check__c`;
    return checkId
        ? api.request.patch(`${base}/${checkId}`, { data: fields })
        : api.request.post(base, { data: fields });
}

async function expectPortwoodOnly(response: APIResponse, what: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), `${what}: ${text.slice(0, 300)}`).toBe(400);
    const errors = JSON.parse(text) as SaveError[];
    expect(errors[0]?.errorCode, what).toBe('FIELD_CUSTOM_VALIDATION_EXCEPTION');
    expect(errors[0]?.message, what).toBe(PORTWOOD_ONLY);
}

async function checkById(api: OrgApi, checkId: string): Promise<CheckRow> {
    const rows = await query<CheckRow>(
        api,
        `SELECT ${CHECK_FIELDS} FROM PW_Background_Check__c WHERE Id = '${checkId}'`
    );
    expect(rows.length, 'The check is there').toBe(1);
    return rows[0];
}

function messagesFor(api: OrgApi, checkId: string, template: string): Promise<number> {
    return count(
        api,
        `SELECT Id FROM PW_Message__c WHERE PW_Related_Record_Id__c = '${checkId}' AND PW_Template_Name__c = '${template}'`
    );
}

/**
 * Two sample people with an earlier check that is not out now, so ordering a new package starts a
 * new check. People whose earlier check carries consent come first, the oldest consent first; the
 * small regression sample has no consent dates, so then any earlier check will do. The exact
 * 30-day and same-package rules are covered by the Apex test
 * consentCountsOnlyForItsOwnCheckAndPackageFor30Days.
 */
async function peopleWithEarlierChecks(api: OrgApi): Promise<[string, string]> {
    const open = new Set(
        (
            await query<{ PW_Contact__c: string }>(
                api,
                "SELECT PW_Contact__c FROM PW_Background_Check__c WHERE PW_Status__c IN ('Requested', 'In Progress') LIMIT 2000"
            )
        ).map((row) => row.PW_Contact__c)
    );
    const people = (
        await query<{ PW_Contact__c: string }>(
            api,
            `SELECT PW_Contact__c FROM PW_Background_Check__c WHERE PW_Package_Name__c != '${NEW_PACKAGE}' ` +
                'ORDER BY PW_Consent_Given_On__c ASC NULLS LAST, CreatedDate LIMIT 2000'
        )
    )
        .map((row) => row.PW_Contact__c)
        .filter((person, index, all) => !open.has(person) && all.indexOf(person) === index);
    expect(people.length, 'The sample data has two people with an earlier check that is not out').toBeGreaterThan(1);
    return [people[0], people[1]];
}

test.describe('PRV-015 Background checks: only Portwood code sets status, consent, and dates', () => {
    test(
        "Only Portwood code changes a check's status, person, consent, or dates @card:PRV-015",
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative @security
            // Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" has a Background Check "BC-2" with Status "Requested"
            const requested = await query<CheckRow>(
                api,
                `SELECT ${CHECK_FIELDS} FROM PW_Background_Check__c WHERE PW_Status__c = 'Requested' ORDER BY CreatedDate LIMIT 1`
            );
            expect(requested.length, 'The sample data has a Requested check').toBe(1);
            const bc2 = requested[0];
            const others = await query<{ Id: string }>(
                api,
                'SELECT Id FROM Contact WHERE Id NOT IN (SELECT PW_Contact__c FROM PW_Background_Check__c) ORDER BY CreatedDate LIMIT 1'
            );
            expect(others.length, 'The sample data has a person with no check').toBe(1);
            const ava = others[0].Id;

            // When "Sam Safety" saves Status "Clear" on "BC-2" straight to the record
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            await expectPortwoodOnly(await saveByHand(api, { PW_Status__c: 'Clear' }, bc2.Id), 'Status by hand');

            // When "Sam Safety" saves "BC-2" straight to the record with Person "Ava Reed"
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            await expectPortwoodOnly(await saveByHand(api, { PW_Contact__c: ava }, bc2.Id), 'Person by hand');

            // When "Sam Safety" creates a Background Check for "Ava Reed" straight to the record with Status "Clear"
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            await expectPortwoodOnly(
                await saveByHand(api, { PW_Contact__c: ava, PW_Status__c: 'Clear' }),
                'A new check in a later status'
            );

            // And "Sam Safety" cannot edit Authorized On, Authorization Form, Check Package, Requested On, Completed On, or Expires On on any check
            const fields = SYSTEM_MANAGED.map((field) => `'PW_Background_Check__c.${field}'`).join(', ');
            expect(
                await count(
                    api,
                    `SELECT Id FROM FieldPermissions WHERE Field IN (${fields}) AND PermissionsEdit = true AND Parent.Name LIKE 'PW%'`
                ),
                'No Portwood permission set lets anyone edit a system-managed check field'
            ).toBe(0);

            // And "BC-2" still has Status "Requested", and "Ava Reed" has no Background Check
            const after = await checkById(api, bc2.Id);
            expect(after.PW_Status__c).toBe('Requested');
            expect(after.PW_Contact__c).toBe(bc2.PW_Contact__c);
            expect(await count(api, `SELECT Id FROM PW_Background_Check__c WHERE PW_Contact__c = '${ava}'`)).toBe(0);
        }
    );

    test(
        'Consent counts only for its own check and package, for 30 days @card:PRV-015',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.requestBackgroundChecks @security
            // Given the Background Checks slot uses the "Demo" adapter
            await useDemo(api, SLOT);
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" signed the Authorization Form for a "Standard County" check 31 days ago
            // And "Cy Lane" signed the Authorization Form for a "Standard County" check 2 days ago
            const [ben, cy] = await peopleWithEarlierChecks(api);

            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" and "Cy Lane" with package "Driving Record"
            const results = await consoleOk<RequestResult[]>(api, 'requestBackgroundChecks', {
                request: { contactIds: [ben, cy], packageName: NEW_PACKAGE }
            });

            // Then both get a Background Check with Status "Consent Needed" and a Message with a link to the consent form
            expect(results.length, 'One answer per person').toBe(2);
            for (const [index, person] of [ben, cy].entries()) {
                const check = await checkById(api, results[index].recordId);
                expect(check.PW_Contact__c, 'The check is the person’s').toBe(person);
                expect(check.PW_Status__c, 'Earlier consent does not count for a new package').toBe('Consent Needed');
                expect(check.PW_Package_Name__c).toBe(NEW_PACKAGE);
                expect(results[index].action, 'The consent form goes out').toBe('Consent');
                expect(results[index].published).toBe(false);
                const messages = await query<{ PW_Body__c: string | null }>(
                    api,
                    `SELECT PW_Body__c FROM PW_Message__c WHERE PW_Related_Record_Id__c = '${check.Id}' ` +
                        `AND PW_Template_Name__c = '${CONSENT_TEMPLATE}' ORDER BY CreatedDate DESC LIMIT 1`
                );
                expect(messages.length, 'A consent message').toBe(1);
                expect(messages[0].PW_Body__c ?? '', 'With a link to the consent form').toContain('#/waivers');
            }

            // And no Outgoing Provider Request is saved
            const ids = results.map((row) => `'${row.recordId}'`).join(', ');
            expect(await count(api, `SELECT Id FROM PW_Provider_Outbox__c WHERE PW_Record_Id__c IN (${ids})`)).toBe(0);
        }
    );

    test.fixme(
        'Consent counts only for its own check and package, for 30 days: a newly signed form orders the check @card:PRV-015',
        { tag: '@api' },
        async () => {
            // Not run yet: no operation records a signed Authorization Form on a check (Authorization
            // Form and Authorized On are system-managed, and the sample data leaves the form blank).
            // The Apex test consentCountsOnlyForItsOwnCheckAndPackageFor30Days covers this step until
            // the card that records the signed form lands.
            // When "Cy Lane" signs the Authorization Form for that "Driving Record" check, and "Sam Safety" requests it again
            // Then one Outgoing Provider Request with Action "Order" is saved, for "Cy Lane"'s "Driving Record" check
        }
    );

    test(
        'A second pre-adverse notice is refused and starts no new wait @card:PRV-015',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative
            // Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" has a Background Check "BC-3" with Status "Needs Review"
            const pending = await query<CheckRow>(
                api,
                `SELECT ${CHECK_FIELDS} FROM PW_Background_Check__c WHERE PW_Status__c = 'Needs Review' ` +
                    'ORDER BY PW_Notice_Sent_On__c ASC NULLS FIRST, CreatedDate LIMIT 1'
            );
            expect(pending.length, 'The sample data has a check that needs review').toBe(1);
            const bc3 = pending[0];

            // And "Sam Safety" sent a Pre-Adverse Notice for "BC-3" 3 days ago
            // (sent here through the operation, today, unless an earlier run sent it)
            const note = 'A record from another county needs a second look.';
            const review = { review: { checkId: bc3.Id, outcome: 'Pre-Adverse Notice', note } };
            if (!bc3.PW_Notice_Sent_On__c) {
                const first = await consoleOk<CheckView>(api, 'reviewBackgroundCheck', review);
                expect(first.noticeSentOn, 'The first notice is sent').not.toBeNull();
            }
            const before = await checkById(api, bc3.Id);
            const notices = await messagesFor(api, bc3.Id, NOTICE_TEMPLATE);

            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck for "BC-3" with outcome "Pre-Adverse Notice" and a note
            const again = await consoleCall(api, 'reviewBackgroundCheck', review);

            // Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
            const text = await again.text();
            expect(again.status(), text.slice(0, 300)).toBe(400);
            expect((JSON.parse(text) as RestError).labelKey).toBe('PW_Error_Prv_Bad_Status_Change');

            // And "BC-3" keeps its Pre-Adverse Notice Sent On from 3 days ago, and no new email is sent
            const after = await checkById(api, bc3.Id);
            expect(after.PW_Notice_Sent_On__c, 'The wait does not restart').toBe(before.PW_Notice_Sent_On__c);
            expect(after.PW_Status__c).toBe('Needs Review');
            expect(await messagesFor(api, bc3.Id, NOTICE_TEMPLATE), 'No new notice email').toBe(notices);
        }
    );
});
