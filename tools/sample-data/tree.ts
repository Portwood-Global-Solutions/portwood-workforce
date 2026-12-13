// Shapes generated records into Salesforce CLI tree-import files (sObject Tree format) and writes a
// plan that `sf data import tree --plan` can load on its own.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Dataset, GenRecord } from './generate.ts';
import type { Plan } from './plan.ts';

/**
 * Records of one object that can go in together: every record they point at is in another group, or
 * in an earlier group of the same object.
 */
export interface Group {
    readonly type: string;
    /** The lowest record depth in the group, for ordering. */
    depth: number;
    readonly records: GenRecord[];
}

/** The composite tree API takes at most 200 records a request. */
export const TREE_LIMIT = 200;

/** Objects that point at each other in a loop (for example Contact and Account), found with Tarjan's method. */
function objectsInLoops(dataset: Dataset): Set<string> {
    const edges = new Map<string, Set<string>>();
    for (const record of dataset.records) {
        for (const ref of record.refs.values()) {
            const target = dataset.byRef.get(ref)?.type;
            if (target !== undefined && target !== record.type) {
                const set = edges.get(record.type) ?? new Set<string>();
                set.add(target);
                edges.set(record.type, set);
            }
        }
    }
    const index = new Map<string, number>();
    const low = new Map<string, number>();
    const stack: string[] = [];
    const onStack = new Set<string>();
    const looped = new Set<string>();
    let counter = 0;
    const visit = (node: string): void => {
        index.set(node, counter);
        low.set(node, counter);
        counter += 1;
        stack.push(node);
        onStack.add(node);
        for (const next of edges.get(node) ?? []) {
            if (!index.has(next)) {
                visit(next);
                low.set(node, Math.min(low.get(node) ?? 0, low.get(next) ?? 0));
            } else if (onStack.has(next)) {
                low.set(node, Math.min(low.get(node) ?? 0, index.get(next) ?? 0));
            }
        }
        if (low.get(node) === index.get(node)) {
            const members: string[] = [];
            let member: string | undefined;
            do {
                member = stack.pop();
                if (member !== undefined) {
                    onStack.delete(member);
                    members.push(member);
                }
            } while (member !== undefined && member !== node);
            if (members.length > 1) {
                members.forEach((name) => looped.add(name));
            }
        }
    };
    for (const type of dataset.byType.keys()) {
        if (!index.has(type)) {
            visit(type);
        }
    }
    return looped;
}

/**
 * Splits the records into groups, parents first. Most objects need one group per wave of records that
 * point at their own object (a guardian before the minor). Objects that point at each other in a loop
 * are split by depth instead, so the loop never stalls. Records in a group are sorted by their
 * required parent, so one request touches as few parent records as it can (fewer row locks).
 * @param dataset generated records
 * @param plan the plan, for object order and required-parent fields
 */
export function groupRecords(dataset: Dataset, plan: Plan): Group[] {
    const order = new Map(plan.objects.map((object, index) => [object.apiName, index]));
    const parentField = new Map(
        plan.objects.map((object) => [
            object.apiName,
            object.fields.find((field) => field.type === 'MasterDetail')?.apiName
        ])
    );
    const looped = objectsInLoops(dataset);
    const wave = new Map<string, number>();
    const groups = new Map<string, Group>();
    for (const record of dataset.records) {
        let own = 0;
        for (const ref of record.refs.values()) {
            const target = dataset.byRef.get(ref);
            if (target?.type === record.type) {
                own = Math.max(own, (wave.get(ref) ?? 0) + 1);
            }
        }
        wave.set(record.ref, own);
        const key = looped.has(record.type) ? `${record.type}|depth ${record.depth}` : `${record.type}|wave ${own}`;
        let group = groups.get(key);
        if (group === undefined) {
            group = { type: record.type, depth: record.depth, records: [] };
            groups.set(key, group);
        }
        group.depth = Math.min(group.depth, record.depth);
        group.records.push(record);
    }
    const sorted = [...groups.values()].sort(
        (a, b) => a.depth - b.depth || (order.get(a.type) ?? 0) - (order.get(b.type) ?? 0)
    );
    for (const group of sorted) {
        const field = parentField.get(group.type);
        if (field !== undefined) {
            const position = (record: GenRecord): number => {
                const ref = record.refs.get(field) ?? '';
                return Number(ref.slice(ref.lastIndexOf('Ref') + 3)) || 0;
            };
            group.records.sort((a, b) => position(a) - position(b) || a.index - b.index);
        }
    }
    return sorted;
}

export interface TreeOptions {
    /** Turns a reference Id into the value to send: a record Id, or `@Ref` for a plan file. */
    readonly resolve: (ref: string) => string | undefined;
    /** The loading user's Id, for currentUser fields. Left out when unknown. */
    readonly userId?: string;
    /** Fields that may be sent for an object. All fields when left out. */
    readonly allowed?: (type: string, field: string) => boolean;
}

/** One record in sObject Tree format. */
export function treeRecord(record: GenRecord, options: TreeOptions): Record<string, unknown> {
    const out: Record<string, unknown> = { attributes: { type: record.type, referenceId: record.ref } };
    const allowed = (field: string): boolean => options.allowed?.(record.type, field) ?? true;
    for (const [field, value] of record.values) {
        if (allowed(field)) {
            out[field] = value;
        }
    }
    for (const [field, ref] of record.refs) {
        const id = options.resolve(ref);
        if (id !== undefined && allowed(field)) {
            out[field] = id;
        }
    }
    if (options.userId !== undefined) {
        for (const field of record.userFields) {
            if (allowed(field)) {
                out[field] = options.userId;
            }
        }
    }
    return out;
}

/**
 * Writes one tree file per group and a plan for `sf data import tree --plan`.
 * @param dataset generated records
 * @param plan the sample-data plan
 * @param folder where to write
 * @param userId the loading user's Id, if known
 * @returns the plan file path
 */
export function writeTreeFiles(dataset: Dataset, plan: Plan, folder: string, userId?: string): string {
    const dataFolder = join(folder, 'data');
    mkdirSync(dataFolder, { recursive: true });
    const items: { sobject: string; files: string[] }[] = [];
    groupRecords(dataset, plan).forEach((group, index) => {
        const name = `${String(index + 1).padStart(3, '0')}-${group.type}.json`;
        const records = group.records.map((record) => treeRecord(record, { resolve: (ref) => `@${ref}`, userId }));
        writeFileSync(join(dataFolder, name), `${JSON.stringify({ records }, null, 2)}\n`);
        items.push({ sobject: group.type, files: [`data/${name}`] });
    });
    const planFile = join(folder, 'plan.json');
    writeFileSync(planFile, `${JSON.stringify(items, null, 2)}\n`);
    return planFile;
}
