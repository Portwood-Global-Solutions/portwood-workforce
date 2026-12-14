// Loads generated records into an org through the REST sObject Collections API (`sf api request
// rest`), one request of up to 200 records of one object per call. Objects with a sample key
// (PW_Seed_Ref__c) are upserted on it, so a request retried after a dropped connection updates the
// records it already made instead of making them twice; the few objects without one are inserted.
// Each request is all-or-nothing, and the record Ids it returns go into the manifest right away.
// Requests run in parallel as soon as every record they point at has an Id. Background Checks and
// Expense Claims go to the scratch-only PW_SeedGuardedRecords instead (SET-017), so their guard
// triggers take the sampled statuses; the seed stops before loading when that class is not in the
// org. Then the late links go in (a corporate partner's Partner Contact, which points at a person who points back at the partner),
// and the Contact and group hours roll-ups run, so the org shows hours without waiting for the night.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Dataset, GenRecord } from './generate.ts';
import type { Manifest } from './manifest.ts';
import { saveManifest } from './manifest.ts';
import type { ObjectDescribe, OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { sampleKeyField } from './plan.ts';
import { API_VERSION } from './org.ts';
import { lateLinksOf } from './partners.ts';
import { pool, query, runSf, sf } from './sf.ts';
import { TREE_LIMIT, groupRecords, treeRecord } from './tree.ts';

export type Log = (line: string) => void;

interface Chunk {
    readonly number: number;
    readonly type: string;
    readonly records: GenRecord[];
    readonly needs: string[];
}

/**
 * Objects whose guard trigger (score/contracts/provider-slots.yaml) refuses sampled statuses from
 * outside Portwood code. Their chunks go to the scratch-only PW_SeedGuardedRecords (SET-017), which
 * turns the guard on around the save; every other chunk goes to sObject Collections.
 */
export const GUARDED_OBJECTS: ReadonlySet<string> = new Set(['PW_Background_Check__c', 'PW_Expense_Claim__c']);
export const SEED_CLASS = 'PW_SeedGuardedRecords';
const SEED_PATH = '/services/apexrest/portwood/seed/guarded';

/**
 * Where one chunk goes: the REST path and method.
 * @param type the chunk's object
 * @param keyField the object's sample key, if it has one
 */
export function saveRoute(type: string, keyField: string | undefined): { path: string; method: 'POST' | 'PATCH' } {
    if (GUARDED_OBJECTS.has(type)) {
        return {
            path: keyField === undefined ? SEED_PATH : `${SEED_PATH}?keyField=${encodeURIComponent(keyField)}`,
            method: 'POST'
        };
    }
    return keyField === undefined
        ? { path: `/services/data/${API_VERSION}/composite/sobjects`, method: 'POST' }
        : { path: `/services/data/${API_VERSION}/composite/sobjects/${type}/${keyField}`, method: 'PATCH' };
}

const RETRYABLE = /UNABLE_TO_LOCK_ROW|REQUEST_RUNNING_TOO_LONG|ECONNRESET|ETIMEDOUT|socket hang up|503|502/i;
const MAX_ATTEMPTS = 4;

function sleep(ms: number): Promise<void> {
    return new Promise((resolve) => setTimeout(resolve, ms));
}

function chunksOf(dataset: Dataset, plan: Plan): Chunk[] {
    const chunks: Chunk[] = [];
    for (const group of groupRecords(dataset, plan)) {
        for (let start = 0; start < group.records.length; start += TREE_LIMIT) {
            const records = group.records.slice(start, start + TREE_LIMIT);
            const needs = new Set<string>();
            for (const record of records) {
                for (const ref of record.refs.values()) {
                    needs.add(ref);
                }
            }
            chunks.push({ number: chunks.length + 1, type: group.type, records, needs: [...needs] });
        }
    }
    return chunks;
}

/** Fields the loading user can set, per object. */
export function createableFields(
    describes: ReadonlyMap<string, ObjectDescribe>
): (type: string, field: string) => boolean {
    return (type, field) => describes.get(type)?.fields.get(field)?.createable === true;
}

export interface LoadOptions {
    readonly org: OrgInfo;
    readonly dataset: Dataset;
    readonly plan: Plan;
    readonly describes: ReadonlyMap<string, ObjectDescribe>;
    readonly manifest: Manifest;
    readonly concurrency: number;
    readonly workDir: string;
    readonly log: Log;
}

async function sendChunk(chunk: Chunk, options: LoadOptions): Promise<void> {
    const { manifest, org } = options;
    const allowed = createableFields(options.describes);
    const records = chunk.records.map((record) => {
        const row = treeRecord(record, { resolve: (ref) => manifest.ids[ref], userId: org.userId, allowed });
        // sObject Collections takes only the type in attributes.
        return { ...row, attributes: { type: record.type } };
    });
    const object = options.plan.objects.find((candidate) => candidate.apiName === chunk.type);
    const keyField = object === undefined ? undefined : sampleKeyField(object);
    const file = join(options.workDir, `request-${String(chunk.number).padStart(4, '0')}-${chunk.type}.json`);
    writeFileSync(file, JSON.stringify({ allOrNone: true, records }));
    for (let attempt = 1; ; attempt += 1) {
        const started = Date.now();
        const outcome = await saveCollection(org.alias, chunk, keyField, file);
        if (outcome.ids !== undefined) {
            for (const [ref, id] of outcome.ids) {
                manifest.ids[ref] = id;
            }
            saveManifest(manifest);
            options.log(
                `  ${chunk.type}: ${chunk.records.length} records (${((Date.now() - started) / 1000).toFixed(1)} s)`
            );
            return;
        }
        if (attempt < MAX_ATTEMPTS && RETRYABLE.test(outcome.message)) {
            options.log(`  ${chunk.type}: retrying after "${outcome.message.slice(0, 80)}"`);
            await sleep(1500 * attempt);
            continue;
        }
        throw new Error(
            `Could not load ${chunk.type} (request ${chunk.number}, ${file}):\n${outcome.message.slice(0, 3000)}`
        );
    }
}

interface SaveResult {
    id?: string;
    success?: boolean;
    errors?: { statusCode?: string; message?: string; fields?: string[] }[];
}

/**
 * Sends one sObject Collections request (all-or-nothing) through `sf api request rest`: an upsert on
 * the sample key when the object has one, else an insert. The Sforce-Duplicate-Rule-Header lets a
 * duplicate rule whose action is Alert save the record, as it would in the app; a rule set to Block
 * still blocks.
 */
async function saveCollection(
    alias: string,
    chunk: Chunk,
    keyField: string | undefined,
    file: string
): Promise<{ ids?: Map<string, string>; message: string }> {
    const { path, method } = saveRoute(chunk.type, keyField);
    const result = await runSf([
        'api',
        'request',
        'rest',
        path,
        '--method',
        method,
        '--body',
        `@${file}`,
        '--header',
        'Sforce-Duplicate-Rule-Header: allowSave=true',
        '--target-org',
        alias
    ]);
    const response = result.result as { statusCode?: number; body?: unknown } | undefined;
    const rows = Array.isArray(response?.body) ? (response.body as SaveResult[]) : undefined;
    if (
        result.status === 0 &&
        rows !== undefined &&
        rows.length === chunk.records.length &&
        rows.every((row) => row.success === true && typeof row.id === 'string')
    ) {
        return { ids: new Map(chunk.records.map((record, index) => [record.ref, rows[index]?.id ?? ''])), message: '' };
    }
    const errors = (rows ?? [])
        .map((row, index) => ({ row, ref: chunk.records[index]?.ref ?? `row ${index}` }))
        .filter(({ row }) =>
            (row.errors ?? []).some((error) => error.statusCode !== 'ALL_OR_NONE_OPERATION_ROLLED_BACK')
        )
        .map(
            ({ row, ref }) =>
                `${ref}: ${(row.errors ?? []).map((e) => `${e.statusCode} ${e.message} ${(e.fields ?? []).join(',')}`).join('; ')}`
        );
    const message =
        errors.length > 0
            ? errors.join('\n')
            : result.message ||
              `HTTP ${String(response?.statusCode)} ${JSON.stringify(response?.body ?? result.raw).slice(0, 2000)}`;
    return { message };
}

/**
 * Loads every record, saves the late links, and runs the hours roll-ups. Loading stops starting new requests after the first failure, waits for the running
 * ones, then throws. The manifest holds every record that made it in.
 */
export async function loadDataset(options: LoadOptions): Promise<void> {
    await requireSeedClass(options);
    await loadChunks(options);
    await saveLateLinks(options);
    await runRollups(options);
}

function loadChunks(options: LoadOptions): Promise<void> {
    mkdirSync(options.workDir, { recursive: true });
    const pending = chunksOf(options.dataset, options.plan);
    const total = pending.length;
    const ids = options.manifest.ids;
    const ready = (chunk: Chunk): boolean => chunk.needs.every((ref) => ids[ref] !== undefined);
    options.log(
        `Loading ${options.dataset.records.length} records in ${total} requests, ${options.concurrency} at a time.`
    );
    return new Promise((resolve, reject) => {
        let running = 0;
        let failure: Error | undefined;
        const tick = (): void => {
            while (failure === undefined && running < options.concurrency) {
                const index = pending.findIndex(ready);
                if (index < 0) {
                    break;
                }
                const [chunk] = pending.splice(index, 1);
                if (chunk === undefined) {
                    break;
                }
                running += 1;
                sendChunk(chunk, options).then(
                    () => {
                        running -= 1;
                        tick();
                    },
                    (error: unknown) => {
                        failure ??= error instanceof Error ? error : new Error(String(error));
                        running -= 1;
                        tick();
                    }
                );
            }
            if (running > 0) {
                return;
            }
            if (failure !== undefined) {
                reject(failure);
            } else if (pending.length > 0) {
                reject(new Error(`${pending.length} requests point at records that never loaded.`));
            } else {
                resolve();
            }
        };
        tick();
    });
}

/**
 * Stops before anything loads when the data has guarded records and the org lacks the scratch-only
 * class that saves them past the guard.
 */
async function requireSeedClass(options: LoadOptions): Promise<void> {
    const guarded = [...GUARDED_OBJECTS].filter((type) => (options.dataset.byType.get(type) ?? []).length > 0);
    if (guarded.length === 0) {
        return;
    }
    const rows = await query(options.org.alias, `SELECT Id FROM ApexClass WHERE Name = '${SEED_CLASS}'`);
    if (rows.length === 0) {
        throw new Error(missingSeedClass(guarded));
    }
}

/** What the loader says when the org lacks PW_SeedGuardedRecords. */
export function missingSeedClass(guarded: readonly string[]): string {
    return (
        `Nothing was loaded: ${guarded.join(' and ')} records need ${SEED_CLASS}, which is not in the org. ` +
        'Deploy force-app/scratch-only (sf project deploy start --source-dir force-app/scratch-only), then run the seed again.'
    );
}

/**
 * Saves the references that could not go in with their record (partners.ts), with one sObject
 * Collections update per 200, and then puts them on the records, so the check after the load expects them.
 */
async function saveLateLinks(options: LoadOptions): Promise<void> {
    const { dataset, manifest, org } = options;
    const links = lateLinksOf(dataset);
    if (links.length === 0) {
        return;
    }
    const allowed = createableFields(options.describes);
    const ready = links.filter(
        (link) =>
            allowed(link.type, link.field) &&
            manifest.ids[link.ref] !== undefined &&
            manifest.ids[link.target] !== undefined
    );
    for (let start = 0; start < ready.length; start += TREE_LIMIT) {
        const slice = ready.slice(start, start + TREE_LIMIT);
        const records = slice.map((link) => ({
            attributes: { type: link.type },
            Id: manifest.ids[link.ref],
            [link.field]: manifest.ids[link.target]
        }));
        const file = join(options.workDir, `late-links-${start / TREE_LIMIT + 1}.json`);
        writeFileSync(file, JSON.stringify({ allOrNone: true, records }));
        const result = await runSf([
            'api',
            'request',
            'rest',
            `/services/data/${API_VERSION}/composite/sobjects`,
            '--method',
            'PATCH',
            '--body',
            `@${file}`,
            '--target-org',
            org.alias
        ]);
        const response = result.result as { body?: unknown } | undefined;
        const rows = Array.isArray(response?.body) ? (response.body as SaveResult[]) : [];
        if (result.status !== 0 || rows.length !== slice.length || rows.some((row) => row.success !== true)) {
            throw new Error(
                `Could not save the late links (${file}):\n${JSON.stringify(response?.body ?? result.message).slice(0, 2000)}`
            );
        }
        for (const link of slice) {
            dataset.byRef.get(link.ref)?.refs.set(link.field, link.target);
        }
    }
    options.log(`  Late links: ${ready.length} (each corporate partner's Partner Contact).`);
}

/** A roll-up the loader runs after the load: the class it needs, and the anonymous Apex for some Ids. */
export interface Rollup {
    readonly name: string;
    readonly className: string;
    readonly type: string;
    readonly script: (ids: readonly string[]) => string;
}

/** Contacts first: the group roll-up adds up its members' Hours This Year. */
const ROLLUPS: readonly Rollup[] = [
    {
        name: 'Contact hours roll-up (Hours.recalculateTotals)',
        className: 'PW_HoursEntryService',
        type: 'Contact',
        script: (ids) =>
            `PW_HoursServices.entry().recalculateTotals(new List<Id>{${ids.map((id) => `'${id}'`).join(',')}});`
    },
    {
        name: 'group hours roll-up (Groups.recalculateGroupHours)',
        className: 'PW_GroupsRollupService',
        type: 'PW_Volunteer_Group__c',
        script: (ids) =>
            `PW_GroupsServices.rollup().recalculateGroupHours(new List<Id>{${ids.map((id) => `'${id}'`).join(',')}});`
    }
];

/** Roll-ups take at most 200 records a call. */
const ROLLUP_CHUNK = 200;
const SALESFORCE_ID = /^[a-zA-Z0-9]{15,18}$/;

/**
 * Runs each roll-up over the records this load made, 200 Ids an anonymous Apex run, in order. A roll-up
 * whose class is not in the org yet is reported and skipped; the load still counts as done.
 */
async function runRollups(options: LoadOptions): Promise<void> {
    const { org } = options;
    const names = ROLLUPS.map((rollup) => `'${rollup.className}'`).join(', ');
    const present = new Set(
        (await query(org.alias, `SELECT Name FROM ApexClass WHERE Name IN (${names})`)).map((row) =>
            String(row['Name'])
        )
    );
    for (const step of planRollups(present, options.dataset, options.manifest)) {
        if (step.chunks === undefined) {
            options.log(`  Skipped the ${step.rollup.name}: ${step.rollup.className} is not in the org yet.`);
            continue;
        }
        const { rollup, chunks } = step;
        const started = Date.now();
        await pool(chunks, options.concurrency, async (chunk) => {
            const file = join(options.workDir, `rollup-${rollup.type}-${chunks.indexOf(chunk) + 1}.apex`);
            writeFileSync(file, `${rollup.script(chunk)}\n`);
            const result = await runSf(['apex', 'run', '--file', file, '--target-org', org.alias]);
            const outcome = result.result as { success?: boolean; compileProblem?: string; exceptionMessage?: string };
            if (result.status !== 0 || outcome?.success !== true) {
                const why = outcome?.compileProblem || outcome?.exceptionMessage || result.message;
                throw new Error(`The ${rollup.name} failed (${file}): ${why}`);
            }
        });
        const count = chunks.reduce((sum, chunk) => sum + chunk.length, 0);
        options.log(`  Ran the ${rollup.name} on ${count} records (${((Date.now() - started) / 1000).toFixed(1)} s).`);
    }
}

export interface RollupStep {
    readonly rollup: Rollup;
    /** Record Ids, 200 a run; undefined when the roll-up's class is not in the org. */
    readonly chunks: string[][] | undefined;
}

/**
 * The roll-ups to run, in order, over the records a load made.
 * @param present the roll-up classes the org has
 * @param dataset generated records
 * @param manifest reference Id to record Id
 */
export function planRollups(
    present: ReadonlySet<string>,
    dataset: Dataset,
    manifest: Pick<Manifest, 'ids'>
): RollupStep[] {
    return ROLLUPS.map((rollup) => {
        if (!present.has(rollup.className)) {
            return { rollup, chunks: undefined };
        }
        const ids = (dataset.byType.get(rollup.type) ?? [])
            .map((record) => manifest.ids[record.ref])
            .filter((id): id is string => id !== undefined && SALESFORCE_ID.test(id));
        const chunks: string[][] = [];
        for (let start = 0; start < ids.length; start += ROLLUP_CHUNK) {
            chunks.push(ids.slice(start, start + ROLLUP_CHUNK));
        }
        return { rollup, chunks };
    });
}

/**
 * Turns on PW_Trigger_Setting__c.PW_Skip_All__c for the loading user, so Portwood triggers skip the
 * load. The manifest remembers the earlier value, so a later run can switch it back if this one stops.
 */
export async function bypassOn(org: OrgInfo, manifest: Manifest, log: Log): Promise<void> {
    const rows = await query(
        org.alias,
        `SELECT Id, PW_Skip_All__c FROM PW_Trigger_Setting__c WHERE SetupOwnerId = '${org.userId}'`
    );
    const row = rows[0];
    if (row !== undefined) {
        const previous = row['PW_Skip_All__c'] === true;
        manifest.bypass = { settingId: String(row['Id']), created: false, previous };
        saveManifest(manifest);
        if (!previous) {
            await sf([
                'data',
                'update',
                'record',
                '--sobject',
                'PW_Trigger_Setting__c',
                '--record-id',
                String(row['Id']),
                '--values',
                'PW_Skip_All__c=true',
                '--target-org',
                org.alias
            ]);
        }
    } else {
        const created = (await sf([
            'data',
            'create',
            'record',
            '--sobject',
            'PW_Trigger_Setting__c',
            '--values',
            `SetupOwnerId=${org.userId} PW_Skip_All__c=true`,
            '--target-org',
            org.alias
        ])) as { id: string };
        manifest.bypass = { settingId: created.id, created: true, previous: false };
        saveManifest(manifest);
    }
    log('Portwood triggers are off for the loading user (PW_Trigger_Setting__c.PW_Skip_All__c).');
}

/** Puts PW_Trigger_Setting__c back the way bypassOn found it. */
export async function bypassOff(org: OrgInfo, manifest: Manifest, log: Log): Promise<void> {
    const bypass = manifest.bypass;
    if (bypass === undefined) {
        return;
    }
    if (bypass.created) {
        await sf([
            'data',
            'delete',
            'record',
            '--sobject',
            'PW_Trigger_Setting__c',
            '--record-id',
            bypass.settingId,
            '--target-org',
            org.alias
        ]);
    } else if (!bypass.previous) {
        await sf([
            'data',
            'update',
            'record',
            '--sobject',
            'PW_Trigger_Setting__c',
            '--record-id',
            bypass.settingId,
            '--values',
            'PW_Skip_All__c=false',
            '--target-org',
            org.alias
        ]);
    }
    delete manifest.bypass;
    saveManifest(manifest);
    log('Portwood triggers are back on.');
}
