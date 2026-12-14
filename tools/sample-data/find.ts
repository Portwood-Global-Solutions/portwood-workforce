// Finds the records this tool made in an org by asking the org, so --reset and --remove work even
// when the local manifest is gone. Each object is found by the first of these it has:
//
//   1. its sample key (rule kind sampleKey, PW_Seed_Ref__c): `WHERE PW_Seed_Ref__c != null`. The key
//      is admin-only and blank on real records, so every record with it is the tool's;
//   2. a digest field the tool always fills: `WHERE <field> LIKE '<SAMPLE_DIGEST_MARK>%'` (portal
//      sessions, login challenges, and rate limit buckets have no sample key; every sample digest starts
//      with the mark). The digests are not required in metadata, so they stay Apex-only;
//   3. a required lookup to an object with a sample key: `WHERE <lookup>.PW_Seed_Ref__c != null`;
//   4. an object with none of those (payout batches) is found through a child that rule 3 finds:
//      `WHERE Id IN (SELECT <child lookup> FROM <child> WHERE <child's required lookup>.PW_Seed_Ref__c != null)`;
//   5. otherwise only the manifest knows the object's records.
//
// An object with a sample key also takes the records whose required lookup points at a sample record
// (rule 3 as a second query). Scripts and people make such records on sample people (a regression
// script pays a sample volunteer, orders their background check): a required lookup does not let its
// parent be deleted while they exist, so the reset could never remove the sample people otherwise.
//
// Queries go 25 to a request through the REST composite batch resource (`sf api request rest`), and
// every page of every answer is read.

import { join } from 'node:path';
import { writeFileSync } from 'node:fs';
import { SAMPLE_DIGEST_MARK } from './generate.ts';
import { API_VERSION } from './org.ts';
import type { OrgInfo } from './org.ts';
import type { Plan, PlanField, PlanObject } from './plan.ts';
import { isReference, sampleKeyField } from './plan.ts';
import { sf } from './sf.ts';

const BATCH_LIMIT = 25;

export interface FindQuery {
    readonly type: string;
    /** How the records are found, for the log. */
    readonly by: string;
    readonly soql: string;
}

export interface Found {
    /** Record Ids by object. */
    readonly ids: Map<string, string[]>;
    /** Objects the org could not answer for (not deployed, or the field is hidden from the user). */
    readonly problems: string[];
    /** Objects only the manifest can find. */
    readonly manifestOnly: string[];
}

/** The SOQL path to a lookup's parent: PW_Contact__c → PW_Contact__r, AccountId → Account. */
function relationshipPath(field: string): string | undefined {
    if (field.endsWith('__c')) {
        return `${field.slice(0, -3)}__r`;
    }
    return field.endsWith('Id') ? field.slice(0, -2) : undefined;
}

/**
 * The digest field the tool fills on every record of an object (writable, never left blank), if it
 * has one: a required one first, then a unique one, then the first.
 * @param object the plan object
 */
export function sampleDigestField(object: PlanObject): PlanField | undefined {
    const always = object.fields.filter(
        (field) =>
            field.rule.kind === 'digest' &&
            field.writable &&
            !(typeof field.rule['blank'] === 'number' && field.rule['blank'] > 0)
    );
    return always.find((field) => field.required) ?? always.find((field) => field.unique) ?? always[0];
}

/** The first required lookup of an object to another object with a sample key, as a SOQL filter. */
function sampleParentFilter(object: PlanObject, plan: Plan): string | undefined {
    for (const field of object.fields) {
        if (field.referenceTo === object.apiName) {
            continue;
        }
        const parent = plan.objects.find((candidate) => candidate.apiName === field.referenceTo);
        const parentKey = parent === undefined ? undefined : sampleKeyField(parent);
        const path = relationshipPath(field.apiName);
        if (field.required && isReference(field) && parentKey !== undefined && path !== undefined) {
            return `${path}.${parentKey} != null`;
        }
    }
    return undefined;
}

/**
 * The query that finds one object's sample records, or undefined when only the manifest can.
 * @param object the plan object
 * @param plan the plan, to see which parents have a sample key
 */
export function findQuery(object: PlanObject, plan: Plan): FindQuery | undefined {
    const key = sampleKeyField(object);
    if (key !== undefined) {
        return { type: object.apiName, by: key, soql: `SELECT Id FROM ${object.apiName} WHERE ${key} != null` };
    }
    const digest = sampleDigestField(object);
    if (digest !== undefined) {
        return {
            type: object.apiName,
            by: `${digest.apiName} (sample digest)`,
            soql: `SELECT Id FROM ${object.apiName} WHERE ${digest.apiName} LIKE '${SAMPLE_DIGEST_MARK}%'`
        };
    }
    const parentFilter = sampleParentFilter(object, plan);
    if (parentFilter !== undefined) {
        return {
            type: object.apiName,
            by: parentFilter.replace(' != null', ''),
            soql: `SELECT Id FROM ${object.apiName} WHERE ${parentFilter}`
        };
    }
    for (const child of plan.objects) {
        const childFilter = child === object ? undefined : sampleParentFilter(child, plan);
        if (
            childFilter === undefined ||
            sampleKeyField(child) !== undefined ||
            sampleDigestField(child) !== undefined
        ) {
            continue;
        }
        const lookup = child.fields.find((field) => isReference(field) && field.referenceTo === object.apiName);
        if (lookup !== undefined) {
            return {
                type: object.apiName,
                by: `${child.apiName}.${lookup.apiName}`,
                soql: `SELECT Id FROM ${object.apiName} WHERE Id IN (SELECT ${lookup.apiName} FROM ${child.apiName} WHERE ${childFilter})`
            };
        }
    }
    return undefined;
}

/**
 * Every query that finds records a reset must remove from one object: its sample records, and, for
 * an object with a sample key, the records whose required lookup points at a sample record.
 * @param object the plan object
 * @param plan the plan
 */
export function findQueries(object: PlanObject, plan: Plan): FindQuery[] {
    const first = findQuery(object, plan);
    if (first === undefined) {
        return [];
    }
    const parentFilter = sampleKeyField(object) === undefined ? undefined : sampleParentFilter(object, plan);
    if (parentFilter === undefined) {
        return [first];
    }
    return [
        first,
        {
            type: object.apiName,
            by: `${parentFilter.replace(' != null', '')} (made on a sample record)`,
            soql: `SELECT Id FROM ${object.apiName} WHERE ${parentFilter}`
        }
    ];
}

interface BatchResult {
    statusCode: number;
    result: unknown;
}

interface QueryPage {
    done?: boolean;
    nextRecordsUrl?: string;
    records?: { Id?: string }[];
}

/**
 * Runs every find query and reads every page.
 * @param org the target org
 * @param plan the sample-data plan
 * @param workDir where to write request bodies
 */
export async function findSampleRecords(org: OrgInfo, plan: Plan, workDir: string): Promise<Found> {
    const ids = new Map<string, string[]>();
    const problems: string[] = [];
    const manifestOnly: string[] = [];
    const seen = new Map<string, Set<string>>();
    // Each item is an object and the URL of the next page to read.
    let pending: { type: string; url: string }[] = [];
    for (const object of plan.objects) {
        const queries = findQueries(object, plan);
        if (queries.length === 0) {
            manifestOnly.push(object.apiName);
        }
        for (const found of queries) {
            pending.push({ type: object.apiName, url: `${API_VERSION}/query?q=${encodeURIComponent(found.soql)}` });
        }
    }
    let requests = 0;
    while (pending.length > 0) {
        const next: { type: string; url: string }[] = [];
        for (let start = 0; start < pending.length; start += BATCH_LIMIT) {
            const batch = pending.slice(start, start + BATCH_LIMIT);
            requests += 1;
            const file = join(workDir, `find-${String(requests).padStart(4, '0')}.json`);
            writeFileSync(
                file,
                JSON.stringify({ batchRequests: batch.map((item) => ({ method: 'GET', url: item.url })) })
            );
            const response = (await sf([
                'api',
                'request',
                'rest',
                `/services/data/${API_VERSION}/composite/batch`,
                '--method',
                'POST',
                '--body',
                `@${file}`,
                '--target-org',
                org.alias
            ])) as { body?: { results?: BatchResult[] } };
            const results = response.body?.results ?? [];
            batch.forEach((item, index) => {
                const entry = results[index];
                if (entry === undefined || entry.statusCode !== 200) {
                    const detail = JSON.stringify(entry?.result ?? 'no answer').slice(0, 300);
                    // An object the org does not have holds no sample records.
                    if (!/INVALID_TYPE/.test(detail)) {
                        problems.push(`${item.type}: ${detail}`);
                    }
                    return;
                }
                const page = entry.result as QueryPage;
                const list = ids.get(item.type) ?? [];
                const listed = seen.get(item.type) ?? new Set<string>();
                seen.set(item.type, listed);
                for (const row of page.records ?? []) {
                    // Two queries can find the same record (a sample record on a sample parent).
                    if (typeof row.Id === 'string' && !listed.has(row.Id)) {
                        listed.add(row.Id);
                        list.push(row.Id);
                    }
                }
                ids.set(item.type, list);
                if (page.done === false && typeof page.nextRecordsUrl === 'string') {
                    next.push({ type: item.type, url: page.nextRecordsUrl.replace(/^\/services\/data\//, '') });
                }
            });
        }
        pending = next;
    }
    return { ids, problems, manifestOnly };
}

/** How many records a find turned up. */
export function foundCount(found: Found): number {
    return [...found.ids.values()].reduce((sum, list) => sum + list.length, 0);
}
