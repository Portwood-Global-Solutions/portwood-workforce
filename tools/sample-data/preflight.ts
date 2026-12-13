// Compares the generated records with what the org says the loading user can do, before anything is
// sent. Finds model gaps: objects missing from the org, fields the plan fills that the user cannot set,
// picklist values the org does not have, and required fields the plan leaves empty.

import type { Dataset } from './generate.ts';
import type { ObjectDescribe } from './org.ts';
import type { Plan } from './plan.ts';
import { sampleKeyField } from './plan.ts';

export interface Preflight {
    /** Problems that stop the load. */
    readonly errors: string[];
    /** Values left out, with the reason. The load goes on without them. */
    readonly skipped: string[];
}

/**
 * Checks the dataset against the org. Drops values the org would refuse and lists them.
 * @param dataset generated records (changed in place: refused values are removed)
 * @param describes what the org has, as the loading user sees it
 * @param plan the plan, for each object's sample key
 */
export function preflight(dataset: Dataset, describes: ReadonlyMap<string, ObjectDescribe>, plan: Plan): Preflight {
    const errors: string[] = [];
    const skipped = new Set<string>();
    for (const object of plan.objects) {
        const keyField = sampleKeyField(object);
        const describe = describes.get(object.apiName);
        const info = keyField === undefined ? undefined : describe?.fields.get(keyField);
        if (keyField !== undefined && describe !== undefined && (info?.createable !== true || !info.updateable)) {
            errors.push(
                `The loading user cannot set ${object.apiName}.${keyField}, the sample key the tool upserts on and removes by. Assign the PW_Admin permission set group.`
            );
        }
    }
    for (const [type, records] of dataset.byType) {
        const describe = describes.get(type);
        if (describe === undefined) {
            errors.push(
                `${type} is not in the org, or the loading user cannot see it. Deploy force-app/core and assign PW_Admin.`
            );
            continue;
        }
        if (!describe.createable) {
            errors.push(`The loading user cannot create ${type} records. Assign PW_Admin.`);
            continue;
        }
        for (const record of records) {
            for (const field of [...record.values.keys(), ...record.refs.keys(), ...record.userFields]) {
                const info = describe.fields.get(field);
                if (info === undefined) {
                    skipped.add(`${type}.${field}: not in the org`);
                } else if (!info.createable) {
                    skipped.add(`${type}.${field}: read-only for the loading user (set by Portwood code)`);
                }
            }
            for (const [field, value] of record.values) {
                const info = describe.fields.get(field);
                if (info === undefined || (info.type !== 'picklist' && info.type !== 'multipicklist')) {
                    continue;
                }
                const active = new Set(info.picklistValues.filter((entry) => entry.active).map((entry) => entry.value));
                const missing = String(value)
                    .split(';')
                    .filter((part) => !active.has(part));
                if (missing.length > 0) {
                    skipped.add(`${type}.${field}: picklist value "${missing.join('", "')}" is not in the org`);
                    if (info.restrictedPicklist) {
                        record.values.delete(field);
                    }
                }
            }
        }
        for (const info of describe.fields.values()) {
            const required = info.createable && !info.nillable && !info.defaultedOnCreate && info.type !== 'boolean';
            if (!required) {
                continue;
            }
            const empty = records.filter(
                (record) =>
                    !record.values.has(info.name) && !record.refs.has(info.name) && !record.userFields.has(info.name)
            );
            if (empty.length > 0) {
                errors.push(
                    `${type}.${info.name} is required, but the plan leaves it empty on ${empty.length} records.`
                );
            }
        }
    }
    return { errors, skipped: [...skipped].sort() };
}
