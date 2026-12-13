// Reads the sample-data plan the model generator writes (score/model/generated/sample-data-plan.json).
// The plan lists every data object in load order with a sample rule for each field.

import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
export const DEFAULT_PLAN = resolve(REPO_ROOT, 'score/model/generated/sample-data-plan.json');

export interface PlanRule {
    readonly kind: string;
    readonly [key: string]: unknown;
}

export interface PlanField {
    readonly apiName: string;
    readonly type: string;
    readonly required: boolean;
    readonly length?: number;
    readonly precision?: number;
    readonly scale?: number;
    readonly unique?: boolean;
    readonly systemManaged?: boolean;
    /** False when no Portwood permission set can edit the field: the tool never writes it. */
    readonly writable: boolean;
    readonly referenceTo?: string;
    readonly values?: readonly string[];
    readonly rule: PlanRule;
}

export interface PlanName {
    readonly type: string;
    readonly rule?: PlanRule;
    readonly format?: string;
}

export interface PlanObject {
    readonly apiName: string;
    readonly area: string;
    readonly label: string;
    readonly count: number;
    /** The count stays the same at every size. */
    readonly fixedCount: boolean;
    /** Lookup fields whose values together never repeat (a join object's pair). Empty when none. */
    readonly unique: readonly string[];
    readonly dependsOn: readonly string[];
    readonly name: PlanName;
    readonly fields: readonly PlanField[];
}

export interface Plan {
    readonly version: number;
    readonly objects: readonly PlanObject[];
}

export class PlanError extends Error {}

function isRecord(value: unknown): value is Record<string, unknown> {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function readRule(value: unknown, where: string): PlanRule {
    if (!isRecord(value) || typeof value['kind'] !== 'string') {
        throw new PlanError(`${where}: a sample rule needs a "kind".`);
    }
    return value as PlanRule;
}

function readValues(value: unknown): string[] | undefined {
    if (!Array.isArray(value)) {
        return undefined;
    }
    return value.map((item) => (isRecord(item) ? String(item['value']) : String(item)));
}

function readField(value: unknown, where: string): PlanField {
    if (!isRecord(value) || typeof value['apiName'] !== 'string' || typeof value['type'] !== 'string') {
        throw new PlanError(`${where}: each field needs an apiName and a type.`);
    }
    const field: PlanField = {
        apiName: value['apiName'],
        type: value['type'],
        required: value['required'] === true,
        length: typeof value['length'] === 'number' ? value['length'] : undefined,
        precision: typeof value['precision'] === 'number' ? value['precision'] : undefined,
        scale: typeof value['scale'] === 'number' ? value['scale'] : undefined,
        unique: value['unique'] === true,
        systemManaged: value['systemManaged'] === true,
        writable: value['writable'] !== false,
        referenceTo: typeof value['referenceTo'] === 'string' ? value['referenceTo'] : undefined,
        values: readValues(value['values']),
        rule: readRule(value['rule'], `${where}.${value['apiName']}`)
    };
    return field;
}

function readObject(value: unknown, index: number): PlanObject {
    if (!isRecord(value) || typeof value['apiName'] !== 'string') {
        throw new PlanError(`objects[${index}]: each object needs an apiName.`);
    }
    const apiName = value['apiName'];
    const name = isRecord(value['name']) ? value['name'] : { type: 'Standard' };
    const fields = Array.isArray(value['fields']) ? value['fields'] : [];
    return {
        apiName,
        area: String(value['area'] ?? ''),
        label: String(value['label'] ?? apiName),
        count: typeof value['count'] === 'number' ? value['count'] : 0,
        fixedCount: value['fixedCount'] === true,
        unique: Array.isArray(value['unique']) ? value['unique'].map(String) : [],
        dependsOn: Array.isArray(value['dependsOn']) ? value['dependsOn'].map(String) : [],
        name: {
            type: String(name['type'] ?? 'Standard'),
            rule: name['rule'] === undefined ? undefined : readRule(name['rule'], `${apiName}.Name`),
            format: typeof name['format'] === 'string' ? name['format'] : undefined
        },
        fields: fields.map((field, fieldIndex) => readField(field, `${apiName}.fields[${fieldIndex}]`))
    };
}

/**
 * Reads and checks the plan file.
 * @param path the plan file
 */
export function readPlan(path: string): Plan {
    let parsed: unknown;
    try {
        parsed = JSON.parse(readFileSync(path, 'utf8'));
    } catch (error) {
        throw new PlanError(`Could not read the sample-data plan at ${path}: ${(error as Error).message}`);
    }
    if (!isRecord(parsed) || parsed['version'] !== 1 || !Array.isArray(parsed['objects'])) {
        throw new PlanError(`The sample-data plan at ${path} is not version 1.`);
    }
    const plan: Plan = { version: 1, objects: parsed['objects'].map(readObject) };
    checkPlan(plan, path);
    return plan;
}

/** Checks the object-level flags against the fields they name. */
function checkPlan(plan: Plan, path: string): void {
    for (const object of plan.objects) {
        for (const name of object.unique) {
            const field = object.fields.find((candidate) => candidate.apiName === name);
            if (field === undefined || !isReference(field)) {
                throw new PlanError(`${path}: ${object.apiName}.unique names ${name}, which is not a lookup field.`);
            }
        }
    }
}

/** Field types whose value is a record Id. */
export function isReference(field: PlanField): boolean {
    return field.type === 'Lookup' || field.type === 'MasterDetail';
}

/** The field that holds the tool's own key (rule kind sampleKey, PW_Seed_Ref__c), if the object has one. */
export function sampleKeyField(object: PlanObject): string | undefined {
    return object.fields.find((field) => field.rule.kind === 'sampleKey')?.apiName;
}

/**
 * Object API names in the order the tool makes records: plan order, except that the object a
 * household rule makes accounts in comes just before the object that has the rule (household
 * accounts are made before the people who live in them).
 */
export function loadOrder(plan: Plan): string[] {
    const order = plan.objects.map((object) => object.apiName);
    for (const object of plan.objects) {
        for (const field of object.fields) {
            const target = field.rule.kind === 'household' ? field.referenceTo : undefined;
            if (target === undefined || target === object.apiName || !order.includes(target)) {
                continue;
            }
            const from = order.indexOf(target);
            const at = order.indexOf(object.apiName);
            if (from > at) {
                order.splice(from, 1);
                order.splice(at, 0, target);
            }
        }
    }
    return order;
}
