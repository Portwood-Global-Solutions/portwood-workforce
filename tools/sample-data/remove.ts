// Deletes exactly the records in the manifest, children before parents, 200 Ids a request through
// the REST sObject Collections delete (`sf api request rest`). Records someone else made are never
// touched, because only Ids this tool created are sent.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Log } from './load.ts';
import type { Manifest } from './manifest.ts';
import { saveManifest, typeOfRef } from './manifest.ts';
import { API_VERSION } from './org.ts';
import type { OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { isReference } from './plan.ts';
import { sf } from './sf.ts';

const DELETE_LIMIT = 200;
/** Objects whose deletes lock shared rows (household accounts, lookups) when run in parallel. */
const ONE_AT_A_TIME = new Set(['Contact', 'Account']);

function sleep(ms: number): Promise<void> {
    return new Promise((resolve) => setTimeout(resolve, ms));
}
/** Already gone: deleted earlier, or removed with a parent record. */
const GONE = new Set(['ENTITY_IS_DELETED', 'INVALID_CROSS_REFERENCE_KEY', 'NOT_FOUND', 'INVALID_ID_FIELD']);

interface DeleteResult {
    id?: string;
    success: boolean;
    errors?: { statusCode?: string; message?: string }[];
}

interface TypeWork {
    readonly type: string;
    readonly refs: string[];
    /** Object types that must be emptied first (they point at this one). */
    readonly after: Set<string>;
}

/**
 * Orders the work: a type waits for every type that points at it and was loaded after it. Load order
 * comes from the manifest (Ids are saved in the order they were created), which breaks loops such as
 * Contact and Account pointing at each other.
 */
function planWork(manifest: Manifest, plan: Plan): TypeWork[] {
    const firstSeen = new Map<string, number>();
    const refsByType = new Map<string, string[]>();
    Object.keys(manifest.ids).forEach((ref, position) => {
        const type = typeOfRef(ref);
        if (!firstSeen.has(type)) {
            firstSeen.set(type, position);
        }
        const list = refsByType.get(type) ?? [];
        list.push(ref);
        refsByType.set(type, list);
    });
    const work = new Map<string, TypeWork>();
    for (const [type, refs] of refsByType) {
        work.set(type, { type, refs, after: new Set() });
    }
    for (const object of plan.objects) {
        const child = work.get(object.apiName);
        if (child === undefined) {
            continue;
        }
        for (const field of object.fields) {
            const parent = field.referenceTo === undefined ? undefined : work.get(field.referenceTo);
            if (!isReference(field) || parent === undefined || parent === child) {
                continue;
            }
            if ((firstSeen.get(child.type) ?? 0) > (firstSeen.get(parent.type) ?? 0)) {
                parent.after.add(child.type);
            }
        }
    }
    return [...work.values()].sort((a, b) => (firstSeen.get(b.type) ?? 0) - (firstSeen.get(a.type) ?? 0));
}

async function deleteIds(
    org: OrgInfo,
    ids: string[],
    file: string
): Promise<{ gone: string[]; failed: string[]; messages: string[] }> {
    // A request file, because `sf api request rest` wants a body entry even for DELETE.
    const request = {
        url: `/services/data/${API_VERSION}/composite/sobjects?ids=${ids.join(',')}&allOrNone=false`,
        method: 'DELETE',
        body: { mode: 'raw', raw: '' }
    };
    writeFileSync(file, JSON.stringify(request));
    const response = (await sf(['api', 'request', 'rest', '--file', file, '--target-org', org.alias])) as {
        statusCode?: number;
        body?: unknown;
    };
    const results = Array.isArray(response.body) ? (response.body as DeleteResult[]) : [];
    const gone: string[] = [];
    const failed: string[] = [];
    const messages: string[] = [];
    ids.forEach((id, index) => {
        const result = results[index];
        const codes = (result?.errors ?? []).map((error) => error.statusCode ?? '');
        if (result?.success === true || (codes.length > 0 && codes.every((code) => GONE.has(code)))) {
            gone.push(id);
        } else {
            failed.push(id);
            messages.push(`${id}: ${(result?.errors ?? []).map((error) => error.message).join('; ') || 'no answer'}`);
        }
    });
    return { gone, failed, messages };
}

/**
 * Deletes every record in the manifest. Returns the Ids it could not delete (left in the manifest).
 * @param org the target org
 * @param manifest what this tool created
 * @param plan the plan, for which objects point at which
 * @param concurrency requests at a time
 * @param workDir where to write request files
 * @param log progress output
 */
export async function removeRecords(
    org: OrgInfo,
    manifest: Manifest,
    plan: Plan,
    concurrency: number,
    workDir: string,
    log: Log
): Promise<string[]> {
    mkdirSync(workDir, { recursive: true });
    let requests = 0;
    const nextFile = (): string => {
        requests += 1;
        return join(workDir, `delete-${String(requests).padStart(4, '0')}.json`);
    };
    const work = planWork(manifest, plan);
    const total = Object.keys(manifest.ids).length;
    log(`Removing ${total} records this tool created, in ${work.length} objects.`);
    const done = new Set<string>();
    const problems: string[] = [];
    const tasks: { type: string; refs: string[] }[] = [];
    const queued = new Set<string>();
    let running = 0;
    const busy = new Set<string>();
    const startedTypes = new Map<string, number>();

    const forget = (refs: readonly string[], gone: readonly string[]): void => {
        const goneIds = new Set(gone);
        for (const ref of refs) {
            const id = manifest.ids[ref];
            if (id !== undefined && goneIds.has(id)) {
                delete manifest.ids[ref];
            }
        }
        saveManifest(manifest);
    };

    const runTask = async (task: { type: string; refs: string[] }): Promise<void> => {
        let ids = task.refs.map((ref) => manifest.ids[ref]).filter((id): id is string => id !== undefined);
        let removed = 0;
        // Retries cover row locks: parallel deletes can briefly lock the same parent or lookup record.
        for (let attempt = 1; attempt <= 3 && ids.length > 0; attempt += 1) {
            if (attempt > 1) {
                await sleep(1500 * attempt);
            }
            const result = await deleteIds(org, ids, nextFile());
            forget(task.refs, result.gone);
            removed += result.gone.length;
            ids = result.failed;
        }
        log(`  ${task.type}: ${removed} removed${ids.length > 0 ? `, ${ids.length} left for the final pass` : ''}`);
    };

    await new Promise<void>((resolve) => {
        const tick = (): void => {
            for (const item of work) {
                if (queued.has(item.type) || ![...item.after].every((type) => done.has(type))) {
                    continue;
                }
                queued.add(item.type);
                const pieces: { type: string; refs: string[] }[] = [];
                for (let start = 0; start < item.refs.length; start += DELETE_LIMIT) {
                    pieces.push({ type: item.type, refs: item.refs.slice(start, start + DELETE_LIMIT) });
                }
                startedTypes.set(item.type, pieces.length);
                tasks.push(...pieces);
            }
            while (running < concurrency && tasks.length > 0) {
                // Contacts and accounts go one request at a time: parallel deletes lock the same rows.
                const index = tasks.findIndex(
                    (candidate) => !ONE_AT_A_TIME.has(candidate.type) || !busy.has(candidate.type)
                );
                if (index < 0) {
                    break;
                }
                const [task] = tasks.splice(index, 1);
                if (task === undefined) {
                    break;
                }
                running += 1;
                busy.add(task.type);
                runTask(task)
                    .catch((error: unknown) => {
                        problems.push(`${task.type}: ${error instanceof Error ? error.message : String(error)}`);
                    })
                    .finally(() => {
                        running -= 1;
                        busy.delete(task.type);
                        const left = (startedTypes.get(task.type) ?? 1) - 1;
                        startedTypes.set(task.type, left);
                        if (left === 0) {
                            done.add(task.type);
                        }
                        tick();
                    });
            }
            if (running === 0 && tasks.length === 0) {
                resolve();
            }
        };
        tick();
    });

    // Final pass, one request at a time, children first: whatever the parallel pass could not remove.
    for (let round = 1; round <= 3; round += 1) {
        const left = planWork(manifest, plan);
        if (left.length === 0) {
            break;
        }
        problems.length = 0;
        for (const item of left) {
            for (let start = 0; start < item.refs.length; start += DELETE_LIMIT) {
                const refs = item.refs.slice(start, start + DELETE_LIMIT);
                const ids = refs.map((ref) => manifest.ids[ref]).filter((id): id is string => id !== undefined);
                try {
                    const result = await deleteIds(org, ids, nextFile());
                    forget(refs, result.gone);
                    problems.push(...result.messages);
                    log(`  ${item.type}: ${result.gone.length} removed in final pass ${round}`);
                } catch (error) {
                    problems.push(`${item.type}: ${error instanceof Error ? error.message : String(error)}`);
                }
            }
        }
        if (problems.length > 0) {
            await sleep(3000);
        }
    }
    return Object.keys(manifest.ids).length === 0 ? [] : problems;
}
