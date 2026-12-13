// Loads generated records into an org through the REST sObject Collections API (`sf api request
// rest`), one request of up to 200 records of one object per call. Objects with a sample key
// (PW_Seed_Ref__c) are upserted on it, so a request retried after a dropped connection updates the
// records it already made instead of making them twice; the few objects without one are inserted.
// Each request is all-or-nothing, and the record Ids it returns go into the manifest right away.
// Requests run in parallel as soon as every record they point at has an Id.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Dataset, GenRecord } from './generate.ts';
import type { Manifest } from './manifest.ts';
import { saveManifest } from './manifest.ts';
import type { ObjectDescribe, OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { sampleKeyField } from './plan.ts';
import { API_VERSION } from './org.ts';
import { query, runSf, sf } from './sf.ts';
import { TREE_LIMIT, groupRecords, treeRecord } from './tree.ts';

export type Log = (line: string) => void;

interface Chunk {
    readonly number: number;
    readonly type: string;
    readonly records: GenRecord[];
    readonly needs: string[];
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
    const path =
        keyField === undefined
            ? `/services/data/${API_VERSION}/composite/sobjects`
            : `/services/data/${API_VERSION}/composite/sobjects/${chunk.type}/${keyField}`;
    const result = await runSf([
        'api',
        'request',
        'rest',
        path,
        '--method',
        keyField === undefined ? 'POST' : 'PATCH',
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
 * Loads every record. Stops starting new requests after the first failure, waits for the running
 * ones, then throws. The manifest holds every record that made it in.
 */
export function loadDataset(options: LoadOptions): Promise<void> {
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
