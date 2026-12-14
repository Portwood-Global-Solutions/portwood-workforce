// Shared steps for the PRV regression scripts (PRV-010). Not a spec: the regression check only looks
// at *.spec.ts files.
//
// - Console operations go through the generated Console REST resource
//   (/services/apexrest/portwood/v1/console/provider-slots/<operation>), as the signed-in admin.
// - Provider answers go through the invocable actions over the REST Actions API, as a Flow would.
// - Reads use the REST query API. Records are made only by the sample data and these operations
//   (tests/regression/README.md, "Writing a script"); nothing is inserted any other way.
// Nothing here prints a session, a username, or an org Id.

import { mkdir, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { APIResponse } from '@playwright/test';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';
import { apexRest, expect } from '../../lib/fixtures.ts';
import { errorLabel } from '../../lib/labels.ts';

/** A short tag for this run, so references made by one run never collide with the next. */
export const RUN = Date.now().toString(36).toUpperCase();

export const SLOTS = ['Background Check', 'Payment', 'Donation', 'Stipend'] as const;
export type Slot = (typeof SLOTS)[number];

export interface SlotStatus {
    slot: Slot;
    adapterKind: string;
    adapterName: string | null;
    ready: boolean;
    reasonKey: string | null;
    lastTestAt: string | null;
}

export interface RecordResult {
    recordId: string | null;
    success: boolean;
    errorKey: string | null;
}

/** Posts a Console operation of the ProviderSlots service. */
export function consoleCall(api: OrgApi, operation: string, body: object = {}): Promise<APIResponse> {
    return api.request.post(apexRest(`console/provider-slots/${operation}`), { data: body });
}

/** Posts a Console operation and returns its answer, failing with the answer's text when it is not 200. */
export async function consoleOk<T>(api: OrgApi, operation: string, body: object = {}): Promise<T> {
    const response = await consoleCall(api, operation, body);
    const text = await response.text();
    expect(response.status(), `${operation} answered: ${text.slice(0, 400)}`).toBe(200);
    return (text ? JSON.parse(text) : null) as T;
}

/** Checks a labeled Portwood error: the status, exactly labelKey and message, and no HTML or stack trace. */
export async function expectRefused(response: APIResponse, labelKey: string, status = 400): Promise<void> {
    const text = await response.text();
    expect(response.status(), `status for ${labelKey}; the answer was: ${text.slice(0, 300)}`).toBe(status);
    expect(text).not.toMatch(/<\s*(!doctype|html|body|head)\b/i);
    expect(text).not.toMatch(/\b(System\.\w+Exception|Class\.PW_\w+|line \d+, column \d+)/);
    const body = JSON.parse(text) as Record<string, unknown>;
    expect(Object.keys(body).sort()).toEqual(['labelKey', 'message']);
    expect(body.labelKey).toBe(labelKey);
    expect(body.message).toBe(errorLabel(labelKey));
}

/** Runs a SOQL query through the REST API and returns its rows (one page is enough for these scripts). */
export async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

/** Counts rows through the REST API. */
export async function count(api: OrgApi, from: string, where: string): Promise<number> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, {
        params: { q: `SELECT COUNT() FROM ${from} WHERE ${where}` }
    });
    const text = await response.text();
    expect(response.status(), `count answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { totalSize: number }).totalSize;
}

interface ActionAnswer<T> {
    isSuccess: boolean;
    errors: Array<{ message: string }> | null;
    outputValues: T | null;
}

/** Runs an invocable action as a Flow would, one input per interview, and returns each output in order. */
export async function invoke<T>(api: OrgApi, action: string, inputs: object[]): Promise<T[]> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/actions/custom/apex/${action}`, {
        data: { inputs }
    });
    const text = await response.text();
    expect(response.status(), `${action} answered: ${text.slice(0, 400)}`).toBe(200);
    const answers = JSON.parse(text) as Array<ActionAnswer<T>>;
    expect(answers).toHaveLength(inputs.length);
    return answers.map((answer, i) => {
        expect(answer.isSuccess, `${action} input ${i}: ${JSON.stringify(answer.errors)}`).toBe(true);
        return answer.outputValues as T;
    });
}

/**
 * Runs an invocable action as a user who may not be allowed to, and says how it ended: the outputs
 * when the action ran, or `refused` when the platform turned the call away first (no access to the
 * action's class). A persona without the right access gets one or the other, never a saved record.
 */
export async function tryInvoke<T>(
    api: OrgApi,
    action: string,
    inputs: object[]
): Promise<{ refused: true } | { refused: false; outputs: T[] }> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/actions/custom/apex/${action}`, {
        data: { inputs }
    });
    if (response.status() !== 200) {
        expect(response.status(), `${action} answered ${response.status()}`).toBeGreaterThanOrEqual(400);
        return { refused: true };
    }
    const answers = (await response.json()) as Array<ActionAnswer<T>>;
    if (answers.some((answer) => !answer.isSuccess)) {
        return { refused: true };
    }
    return { refused: false, outputs: answers.map((answer) => answer.outputValues as T) };
}

/**
 * Expects every outcome of an action run by a user without the PW_Provider_Intake custom permission
 * to fail with PW_Error_Not_Authorized, or the call itself to be refused before the action runs.
 */
export function expectNotAuthorized(answer: { refused: true } | { refused: false; outputs: RecordResult[] }): void {
    if (answer.refused) {
        return;
    }
    for (const outcome of answer.outputs) {
        expect(outcome.success).toBe(false);
        expect(outcome.errorKey).toBe('PW_Error_Not_Authorized');
    }
}

/** Today, and other days, as yyyy-mm-dd in the org's local calendar (the runner's time zone is close enough for dates). */
export function day(offset = 0, from = new Date()): string {
    const date = new Date(from.getFullYear(), from.getMonth(), from.getDate() + offset);
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}

/** The first and last day of last month. */
export function lastMonth(): { startDate: string; endDate: string } {
    const now = new Date();
    return {
        startDate: day(0, new Date(now.getFullYear(), now.getMonth() - 1, 1)),
        endDate: day(0, new Date(now.getFullYear(), now.getMonth(), 0))
    };
}

/** Each slot's status, by slot. */
export async function slotStatuses(api: OrgApi): Promise<Map<Slot, SlotStatus>> {
    const rows = await consoleOk<SlotStatus[]>(api, 'getSlotStatuses');
    return new Map(rows.map((row) => [row.slot, row]));
}

export interface SlotConfig {
    slot: Slot;
    adapterKind: string;
    adapterName?: string | null;
    giveUrl?: string | null;
}

/**
 * Picks a slot's adapter with configureSlot and waits for the background metadata deployment, so the
 * next call sees it. Does nothing when the slot already has that adapter (and Give link).
 */
export async function useAdapter(api: OrgApi, config: SlotConfig): Promise<SlotStatus> {
    const wanted = (status: SlotStatus | undefined) =>
        status?.adapterKind === config.adapterKind &&
        (config.adapterName ? status.adapterName === config.adapterName : true);
    const before = (await slotStatuses(api)).get(config.slot);
    if (wanted(before) && config.giveUrl === undefined) {
        return before as SlotStatus;
    }
    await consoleOk<SlotStatus>(api, 'configureSlot', { input: { adapterName: null, giveUrl: null, ...config } });
    let now: SlotStatus | undefined;
    await expect
        .poll(
            async () => {
                now = (await slotStatuses(api)).get(config.slot);
                return wanted(now) && (config.giveUrl === undefined || (await giveLinkMatches(api, config.giveUrl)));
            },
            { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }
        )
        .toBe(true);
    return now as SlotStatus;
}

async function giveLinkMatches(api: OrgApi, giveUrl: string | null): Promise<boolean> {
    const rows = await query<{ PW_Give_Url__c: string | null }>(
        api,
        "SELECT PW_Give_Url__c FROM PW_Provider_Adapter__mdt WHERE PW_Slot__c = 'Donation' AND PW_Active__c = true"
    );
    return rows.some((row) => (row.PW_Give_Url__c ?? null) === giveUrl);
}

/** Puts every slot back on its Manual adapter, as Portwood ships. */
export async function useManualEverywhere(api: OrgApi): Promise<void> {
    for (const slot of SLOTS) {
        await useAdapter(api, { slot, adapterKind: 'Manual' });
    }
}

export interface Person {
    Id: string;
    Name: string;
}

/** Active volunteers from the sample data, oldest first, so a run's picks are stable. */
export async function volunteers(api: OrgApi, limit: number, offset = 0): Promise<Person[]> {
    const rows = await query<Person>(
        api,
        `SELECT Id, Name FROM Contact WHERE PW_Volunteer_Status__c = 'Active' ORDER BY CreatedDate, Id LIMIT ${limit} OFFSET ${offset}`
    );
    expect(rows.length, `the sample data has ${limit} active volunteers from ${offset}`).toBe(limit);
    return rows;
}

/**
 * Turns Stipends on or off with Setup.setFeatures, as an admin does on the Settings screen, and waits
 * for the background metadata deployment so the next call sees it.
 */
export async function setStipends(api: OrgApi, enabled: boolean): Promise<void> {
    const now = async () =>
        (
            await query<{ PW_Stipends_Enabled__c: boolean }>(
                api,
                "SELECT PW_Stipends_Enabled__c FROM PW_Settings__mdt WHERE DeveloperName = 'Default'"
            )
        )[0]?.PW_Stipends_Enabled__c === true;
    if ((await now()) === enabled) {
        return;
    }
    const response = await api.request.post(apexRest('console/setup/setFeatures'), {
        data: { toggles: [{ featureKey: 'stipends', enabled }] }
    });
    expect(response.status(), `setFeatures answered: ${(await response.text()).slice(0, 300)}`).toBe(200);
    await expect.poll(now, { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }).toBe(enabled);
}

/**
 * An active volunteer with an email address (a portal sign-in needs one) who has made the fewest
 * claims today, so a day of repeated runs stays under the 10 claims a person may make a day.
 */
export async function claimant(api: OrgApi, skip: string[] = []): Promise<Person> {
    const people = (
        await query<Person>(
            api,
            "SELECT Id, Name FROM Contact WHERE PW_Volunteer_Status__c = 'Active' AND Email != null ORDER BY CreatedDate, Id LIMIT 40"
        )
    ).filter((person) => !skip.includes(person.Id));
    expect(people.length, 'the sample data has active volunteers with an email address').toBeGreaterThan(0);
    const today = new Map(
        (
            await query<{ PW_Contact__c: string; expr0: number }>(
                api,
                'SELECT PW_Contact__c, COUNT(Id) FROM PW_Expense_Claim__c WHERE CreatedDate = TODAY GROUP BY PW_Contact__c'
            )
        ).map((row) => [row.PW_Contact__c, row.expr0])
    );
    return [...people].sort((a, b) => (today.get(a.Id) ?? 0) - (today.get(b.Id) ?? 0))[0];
}

/** A small JPEG, by its first bytes, as a receipt photo. */
export const RECEIPT_JPEG = Buffer.from('ffd8ffe000104a464946000101', 'hex').toString('base64');

/**
 * Runs a step that changes a provider slot or saves test provider requests while no other worker does.
 * The regression workers share one org, so a script that counts the Outgoing Provider Requests it saved,
 * or needs a slot to stay on its adapter, would otherwise see another script's. The lock is a folder in
 * the machine's temp folder (making a folder either succeeds or fails, never both); one older than five
 * minutes is left over from a stopped run and is cleared.
 */
export async function aloneWithTheSlots<T>(step: () => Promise<T>): Promise<T> {
    const lock = join(tmpdir(), 'pw-regression-provider-slots.lock');
    const deadline = Date.now() + 300_000;
    for (;;) {
        try {
            await mkdir(lock);
            break;
        } catch (error) {
            if ((error as NodeJS.ErrnoException).code !== 'EEXIST') {
                throw error;
            }
            const made = (await stat(lock).catch(() => null))?.mtimeMs ?? Date.now();
            if (Date.now() - made > 300_000) {
                await rm(lock, { recursive: true, force: true });
            }
            expect(Date.now(), 'waited 5 minutes for another script to finish with the provider slots').toBeLessThan(
                deadline
            );
            await new Promise((resolve) => setTimeout(resolve, 500));
        }
    }
    try {
        return await step();
    } finally {
        await rm(lock, { recursive: true, force: true });
    }
}

/** The record Ids a list of RecordResults names, checking every one succeeded. */
export function savedIds(results: RecordResult[]): string[] {
    for (const [i, row] of results.entries()) {
        expect(row.success, `result ${i}: ${row.errorKey}`).toBe(true);
    }
    return results.map((row) => row.recordId as string);
}

// ---- Background checks

export interface CheckRow {
    Id: string;
    PW_Contact__c: string;
    PW_Status__c: string;
    PW_Package_Name__c: string | null;
    PW_Requested_On__c: string | null;
    PW_Completed_On__c: string | null;
    PW_Expires_On__c: string | null;
    PW_Provider_Ref__c: string | null;
    PW_Request_Id__c: string | null;
    PW_Notice_Sent_On__c: string | null;
    PW_Reviewed_By__c: string | null;
    PW_Decision_Note__c: string | null;
}

export interface ProviderRequestResult {
    requestKey: string | null;
    slot: string;
    recordId: string;
    action: string;
    published: boolean;
}

const CHECK_FIELDS =
    'Id, PW_Contact__c, PW_Status__c, PW_Package_Name__c, PW_Requested_On__c, PW_Completed_On__c, PW_Expires_On__c, ' +
    'PW_Provider_Ref__c, PW_Request_Id__c, PW_Notice_Sent_On__c, PW_Reviewed_By__c, PW_Decision_Note__c';

/** A Background Check as it is now. */
export async function check(api: OrgApi, checkId: string): Promise<CheckRow> {
    const [row] = await query<CheckRow>(
        api,
        `SELECT ${CHECK_FIELDS} FROM PW_Background_Check__c WHERE Id = '${checkId}'`
    );
    expect(row, `Background Check ${checkId}`).toBeTruthy();
    return row;
}

/**
 * People from the sample data who signed the consent form and have no check out now, so ordering a
 * check for them sends it to the provider at once.
 */
export async function consentedPeople(api: OrgApi, needed: number): Promise<string[]> {
    const rows = await query<{ PW_Contact__c: string }>(
        api,
        'SELECT PW_Contact__c FROM PW_Background_Check__c WHERE PW_Consent_Given_On__c != null ORDER BY PW_Contact__c'
    );
    const open = new Set(
        (
            await query<{ PW_Contact__c: string }>(
                api,
                "SELECT PW_Contact__c FROM PW_Background_Check__c WHERE PW_Status__c IN ('Requested', 'In Progress')"
            )
        ).map((row) => row.PW_Contact__c)
    );
    const people = [...new Set(rows.map((row) => row.PW_Contact__c))].filter((id) => !open.has(id));
    expect(
        people.length,
        `the sample data has ${needed} people who consented and have no check out`
    ).toBeGreaterThanOrEqual(needed);
    return people.slice(0, needed);
}

/** Active volunteers who have never had a background check, so they have not consented. */
export async function peopleWithoutChecks(api: OrgApi, needed: number): Promise<string[]> {
    const rows = await query<{ Id: string }>(
        api,
        "SELECT Id FROM Contact WHERE PW_Volunteer_Status__c = 'Active' AND Id NOT IN (SELECT PW_Contact__c FROM PW_Background_Check__c) ORDER BY CreatedDate, Id"
    );
    expect(rows.length, `the sample data has ${needed} volunteers with no check`).toBeGreaterThanOrEqual(needed);
    return rows.slice(0, needed).map((row) => row.Id);
}

/** Orders checks through the Console operation and returns one result per person, in order. */
export function orderChecks(
    api: OrgApi,
    contactIds: string[],
    packageName = 'Standard County'
): Promise<ProviderRequestResult[]> {
    return consoleOk<ProviderRequestResult[]>(api, 'requestBackgroundChecks', { request: { contactIds, packageName } });
}

export interface CheckResultInput {
    requestKey: string;
    checkId: string;
    status: string;
    completedOn?: string | null;
    expiresOn?: string | null;
    providerReference: string;
}

/** Sends check results through the Record Background Check Result action, as an adapter's Flow would. */
export function recordCheckResults(api: OrgApi, results: CheckResultInput[]): Promise<RecordResult[]> {
    return invoke<RecordResult>(api, 'PW_RecordBackgroundCheckResultAction', results);
}

/**
 * Orders a fresh check for each person (the Background Checks slot on Demo) and returns the checks
 * with their request keys.
 */
export async function requestedChecks(
    api: OrgApi,
    contactIds: string[]
): Promise<Array<{ checkId: string; requestKey: string }>> {
    const results = await orderChecks(api, contactIds);
    return results.map((row) => {
        expect(row.published, `check ${row.recordId} went to the provider`).toBe(true);
        return { checkId: row.recordId, requestKey: row.requestKey as string };
    });
}

/** Messages logged for a person from a template, about a record. */
export async function waitForMessage(
    api: OrgApi,
    contactId: string,
    template: string,
    relatedId?: string
): Promise<void> {
    const related = relatedId ? ` AND PW_Related_Record_Id__c = '${relatedId}'` : '';
    await expect
        .poll(
            () =>
                count(
                    api,
                    'PW_Message__c',
                    `PW_Contact__c = '${contactId}' AND PW_Template_Name__c = '${template}'${related}`
                ),
            {
                timeout: 60_000,
                intervals: [1_000, 2_000, 5_000]
            }
        )
        .toBeGreaterThan(0);
}

/** The signed-in user's Id (the admin the scripts run as). */
export async function myUserId(api: OrgApi): Promise<string> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/chatter/users/me`);
    expect(response.status()).toBe(200);
    return ((await response.json()) as { id: string }).id;
}

/** Orders one check per person and records the given status for each, so each is ready for a review. */
export async function checksWithStatus(
    api: OrgApi,
    people: string[],
    status: string,
    tag: string
): Promise<Array<{ checkId: string; requestKey: string }>> {
    const checks = await requestedChecks(api, people);
    const results = await recordCheckResults(
        api,
        checks.map((row, i) => ({ ...row, status, completedOn: day(), providerReference: `DEMO-BC-${RUN}-${tag}${i}` }))
    );
    for (const row of results) {
        expect(row.success, String(row.errorKey)).toBe(true);
    }
    return checks;
}

/** An Id shaped like a record's of the object that no record has (no card operation deletes records). */
export async function missingId(api: OrgApi, objectName: string): Promise<string> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/sobjects/${objectName}/describe`);
    expect(response.status()).toBe(200);
    const prefix = ((await response.json()) as { keyPrefix: string }).keyPrefix;
    return `${prefix}${'0'.repeat(12)}`;
}

export interface CheckView {
    checkId: string;
    contactId: string;
    status: string;
    noticeSentOn: string | null;
    nextStepDue: string | null;
}
