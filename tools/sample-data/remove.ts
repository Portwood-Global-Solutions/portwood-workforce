// Deletes the records this tool made, children before parents, 200 Ids a request through the REST
// sObject Collections delete (`sf api request rest`). The Ids come from the manifest and from the org
// itself (find.ts: records with a sample key, a sample digest, or a parent with a sample key), so
// records someone else made are never sent.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Log } from './load.ts';
import type { Manifest } from './manifest.ts';
import { saveManifest } from './manifest.ts';
import { API_VERSION } from './org.ts';
import type { OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { isReference, loadOrder } from './plan.ts';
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
    readonly ids: string[];
    /** Object types that must be emptied first (they point at this one). */
    readonly after: Set<string>;
}

/**
 * Orders the work: a type waits for every type that points at it and is made after it. The order the
 * tool makes objects in (plan order, household accounts before their people) breaks loops such as
 * Contact and Account pointing at each other: people go before their household accounts, because
 * deleting an account deletes its contacts.
 */
function planWork(remaining: ReadonlyMap<string, ReadonlySet<string>>, plan: Plan): TypeWork[] {
    const order = loadOrder(plan);
    const position = (type: string): number => {
        const at = order.indexOf(type);
        return at < 0 ? order.length : at;
    };
    const work = new Map<string, TypeWork>();
    for (const [type, ids] of remaining) {
        if (ids.size > 0) {
            work.set(type, { type, ids: [...ids], after: new Set() });
        }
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
            if (position(child.type) > position(parent.type)) {
                parent.after.add(child.type);
            }
        }
    }
    return [...work.values()].sort((a, b) => position(b.type) - position(a.type));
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
 * Deletes the given records. Returns the problems for the records it could not delete (their Ids stay
 * in the manifest when the manifest had them).
 * @param org the target org
 * @param targets record Ids to delete, by object
 * @param manifest what this tool created (Ids it deletes are taken out)
 * @param plan the plan, for which objects point at which
 * @param concurrency requests at a time
 * @param workDir where to write request files
 * @param log progress output
 */
export async function removeRecords(
    org: OrgInfo,
    targets: ReadonlyMap<string, readonly string[]>,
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
    const refById = new Map(Object.entries(manifest.ids).map(([ref, id]) => [id, ref]));
    const remaining = new Map<string, Set<string>>();
    for (const [type, ids] of targets) {
        remaining.set(type, new Set(ids));
    }
    const work = planWork(remaining, plan);
    const total = work.reduce((sum, item) => sum + item.ids.length, 0);
    log(`Removing ${total} records this tool created, in ${work.length} objects.`);
    const done = new Set<string>();
    const problems: string[] = [];
    const tasks: { type: string; ids: string[] }[] = [];
    const queued = new Set<string>();
    let running = 0;
    const busy = new Set<string>();
    const startedTypes = new Map<string, number>();

    const forget = (type: string, gone: readonly string[]): void => {
        for (const id of gone) {
            remaining.get(type)?.delete(id);
            const ref = refById.get(id);
            if (ref !== undefined) {
                delete manifest.ids[ref];
            }
        }
        saveManifest(manifest);
    };

    const runTask = async (task: { type: string; ids: string[] }): Promise<void> => {
        let ids = task.ids;
        let removed = 0;
        // Retries cover row locks: parallel deletes can briefly lock the same parent or lookup record.
        for (let attempt = 1; attempt <= 3 && ids.length > 0; attempt += 1) {
            if (attempt > 1) {
                await sleep(1500 * attempt);
            }
            const result = await deleteIds(org, ids, nextFile());
            forget(task.type, result.gone);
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
                const pieces: { type: string; ids: string[] }[] = [];
                for (let start = 0; start < item.ids.length; start += DELETE_LIMIT) {
                    pieces.push({ type: item.type, ids: item.ids.slice(start, start + DELETE_LIMIT) });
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
        const left = planWork(remaining, plan);
        if (left.length === 0) {
            break;
        }
        problems.length = 0;
        for (const item of left) {
            for (let start = 0; start < item.ids.length; start += DELETE_LIMIT) {
                const ids = item.ids.slice(start, start + DELETE_LIMIT);
                try {
                    const result = await deleteIds(org, ids, nextFile());
                    forget(item.type, result.gone);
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
    const left = [...remaining.values()].reduce((sum, ids) => sum + ids.size, 0);
    if (left === 0) {
        return [];
    }
    return problems.length > 0 ? problems : [`${left} records could not be removed.`];
}
