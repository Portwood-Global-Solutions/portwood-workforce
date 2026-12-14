// Loads score/contracts/*.yaml into one normalized model that the generator and the validator share.
// Loading never throws for a bad contract: problems are collected so the validator can list them all.

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';

export const PRIMITIVES = [
    'Id',
    'String',
    'Boolean',
    'Integer',
    'Long',
    'Decimal',
    'Double',
    'Date',
    'Datetime'
] as const;
export type Primitive = (typeof PRIMITIVES)[number];

export const CALLERS = ['staff', 'lwc', 'flow', 'guestToken', 'leadToken', 'kioskToken', 'public', 'system'] as const;
export type Caller = (typeof CALLERS)[number];
export const TOKEN_CALLERS: readonly Caller[] = ['guestToken', 'leadToken', 'kioskToken'];
/**
 * Staff surfaces that call Apex through `@AuraEnabled`: LWC record pages and quick actions (`lwc`)
 * and Flow screen components (`flow`). The React Console (`staff`) cannot; it uses Apex REST.
 */
export const AURA_CALLERS: readonly Caller[] = ['lwc', 'flow'];

export const EXPOSURES = ['aura', 'invocable', 'rest', 'internal'] as const;
export type Exposure = (typeof EXPOSURES)[number];

export const ACCESS = [
    'Admin',
    'Coordinator',
    'ShiftLead',
    'EventStaff',
    'ChapterCoordinator',
    'SafetyOfficer'
] as const;

/** The identity scope each token caller needs (the PW_Identity.SCOPE_* constants). */
export const SCOPE_OF: Readonly<Record<string, string>> = {
    guestToken: 'SELF',
    leadToken: 'LEAD',
    kioskToken: 'KIOSK'
};

export type TypeRef =
    | { kind: 'primitive'; name: Primitive }
    | { kind: 'enum'; name: string }
    | { kind: 'type'; name: string }
    | { kind: 'list'; of: TypeRef }
    | { kind: 'map'; of: TypeRef }
    | { kind: 'unknown'; name: string };

export interface Field {
    name: string;
    type: TypeRef;
    raw: string;
    optional: boolean;
    maxLength?: number;
    maxItems?: number;
    /** The smallest number allowed, for a number field. */
    min?: number;
    /** The largest number allowed, for a number field. */
    max?: number;
    format?: string;
    description?: string;
}

export interface TypeDef {
    name: string;
    description: string;
    fields: Field[];
    source: string;
}

export interface EnumDef {
    name: string;
    values: string[];
    source: string;
}

export interface Budget {
    soql: number;
    dml: number;
    cpuMs: number;
    rows?: number;
    heapKb?: number;
}

export type Audience = 'staff' | 'portal' | 'public' | 'internal';

export interface Operation {
    service: string;
    name: string;
    /** The part of the service that builds this operation; one task card owns each part. */
    part: string;
    key: string;
    summary: string;
    callers: Caller[];
    exposure: Exposure[];
    invocable?: string;
    /** Staff accesses whose permission sets get class access to the invocable action, for Flows they run (A31). */
    flowUsers?: string[];
    rest?: string;
    cacheable: boolean;
    inputs: Field[];
    output: TypeRef;
    outputRaw: string;
    errors: string[];
    reads: string[];
    writes: string[];
    publishes: string[];
    budget: Budget;
    /** staff: on the staff controller; portal: token callers on the guest controller; public: guest controller, no session. */
    audience: Audience;
}

export interface Job {
    name: string;
    schedule: string;
    calls: string;
    batchSize?: number;
}

/** A before-save trigger that refuses changes made outside Portwood code (A32). */
export interface Guard {
    name: string;
    object: string;
    error: string;
    summary: string;
}

export interface Part {
    name: string;
    summary: string;
}

/** One method of a provider interface; types are plain Apex types, such as Id or Map<String, String>. */
export interface ProviderMethod {
    name: string;
    summary: string;
    params: { name: string; type: string; description: string }[];
    returns: { type: string; description: string };
}

/**
 * An extension point (A22): an Apex interface that another class implements, named in a Portwood
 * Settings field. The generator writes the interface and a resolver that reads the setting.
 */
export interface Provider {
    name: string;
    summary: string;
    /** The PW_Settings__mdt field that names the implementing class. */
    setting: string;
    /** The label key the resolver throws when the setting is blank or names no implementation. */
    error: string;
    methods: ProviderMethod[];
}

export const DEFAULT_PART = 'Core';

export interface Contract {
    file: string;
    service: string;
    module: string;
    folder: string;
    summary: string;
    access: string[];
    parts: Part[];
    objects: Record<string, string>;
    enums: EnumDef[];
    types: TypeDef[];
    errors: Record<string, string>;
    operations: Operation[];
    jobs: Job[];
    guards: Guard[];
    providers: Provider[];
}

export interface Problem {
    file: string;
    message: string;
}

export interface ContractSet {
    contracts: Contract[];
    /** Permission set API name per access name (Admin to PW_Admin), from score/model/permission-sets.yaml. */
    permissionSets: Map<string, string>;
    types: Map<string, TypeDef>;
    enums: Map<string, EnumDef>;
    errors: Map<string, { text: string; source: string }>;
    operations: Map<string, Operation>;
    problems: Problem[];
}

export const CONTRACT_DIR = join('score', 'contracts');
const COMMON_FILE = '_common.yaml';
const PERMISSION_SET_FILE = join('score', 'model', 'permission-sets.yaml');

type Raw = Record<string, unknown>;

function isRecord(value: unknown): value is Raw {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function asStringList(value: unknown): string[] {
    return Array.isArray(value) ? value.map((item) => String(item)) : [];
}

function asRecord(value: unknown): Raw {
    return isRecord(value) ? value : {};
}

/** Splits `Map<String, List<Id>>` style type text into a reference, resolving names later. */
export function parseTypeText(text: string): { ref: TypeRef; optional: boolean } {
    let body = text.trim();
    let optional = false;
    if (body.endsWith('?')) {
        optional = true;
        body = body.slice(0, -1).trim();
    }
    return { ref: parseBody(body), optional };
}

function parseBody(body: string): TypeRef {
    const list = /^List<(.+)>$/.exec(body);
    if (list) {
        return { kind: 'list', of: parseBody(list[1] ?? '') };
    }
    const map = /^Map<\s*String\s*,(.+)>$/.exec(body);
    if (map) {
        return { kind: 'map', of: parseBody(map[1] ?? '') };
    }
    if ((PRIMITIVES as readonly string[]).includes(body)) {
        return { kind: 'primitive', name: body as Primitive };
    }
    return { kind: 'unknown', name: body };
}

/**
 * The keys a field map may have. Anything else is a mistake, most often a description with a comma in
 * a `{ ... }` map: YAML ends a plain value there at the first ", ", so the rest of the sentence becomes
 * a stray key the generators never see (A30).
 */
const FIELD_KEYS = new Set(['type', 'optional', 'maxLength', 'maxItems', 'min', 'max', 'format', 'description']);

function parseField(name: string, spec: unknown, file: string, problems: Problem[], where: string): Field {
    if (typeof spec === 'string') {
        const { ref, optional } = parseTypeText(spec);
        return { name, type: ref, raw: spec, optional };
    }
    if (isRecord(spec) && typeof spec.type === 'string') {
        for (const key of Object.keys(spec).filter((key) => !FIELD_KEYS.has(key))) {
            problems.push({
                file,
                message:
                    `${where}.${name} has an unknown key "${key}"; a description with a comma in a { } map ` +
                    'needs quotes, or YAML cuts it at the comma'
            });
        }
        const { ref, optional } = parseTypeText(spec.type);
        const field: Field = { name, type: ref, raw: spec.type, optional: optional || spec.optional === true };
        if (typeof spec.maxLength === 'number') {
            field.maxLength = spec.maxLength;
        }
        if (typeof spec.maxItems === 'number') {
            field.maxItems = spec.maxItems;
        }
        if (typeof spec.min === 'number') {
            field.min = spec.min;
        }
        if (typeof spec.max === 'number') {
            field.max = spec.max;
        }
        if (typeof spec.format === 'string') {
            field.format = spec.format;
        }
        if (typeof spec.description === 'string') {
            field.description = spec.description;
        }
        return field;
    }
    problems.push({ file, message: `field ${name} needs a type` });
    return { name, type: { kind: 'unknown', name: String(spec) }, raw: String(spec), optional: false };
}

function parseFields(value: unknown, file: string, problems: Problem[], where: string): Field[] {
    return Object.entries(asRecord(value)).map(([name, spec]) => parseField(name, spec, file, problems, where));
}

/**
 * Who reaches an operation, which decides what the generator emits for it. Portal and public
 * operations go on the generated portal REST resource; staff operations on the Console REST
 * resource. An operation with its own hand-built REST class (rest: PW_*Resource) is internal here.
 * The `lwc` and `flow` callers add an Aura controller method; they do not change the audience.
 */
function audienceOf(callers: Caller[], exposure: Exposure[], customRest: boolean): Audience {
    if (callers.some((caller) => TOKEN_CALLERS.includes(caller))) {
        return 'portal';
    }
    if (callers.includes('public') && exposure.includes('rest') && !customRest) {
        return 'public';
    }
    if (callers.includes('staff') && exposure.includes('aura')) {
        return 'staff';
    }
    return 'internal';
}

function parseOperation(
    service: string,
    defaultPart: string,
    name: string,
    spec: Raw,
    file: string,
    problems: Problem[]
): Operation {
    const callers = asStringList(spec.callers) as Caller[];
    const exposure = asStringList(spec.exposure) as Exposure[];
    const outputRaw = typeof spec.output === 'string' ? spec.output : '';
    if (!outputRaw) {
        problems.push({ file, message: `${name}: output is required` });
    }
    const budget = asRecord(spec.budget);
    const op: Operation = {
        service,
        name,
        key: `${service}.${name}`,
        part: typeof spec.part === 'string' ? spec.part : defaultPart,
        summary: typeof spec.summary === 'string' ? spec.summary : '',
        callers,
        exposure,
        cacheable: spec.cacheable === true,
        inputs: parseFields(spec.inputs, file, problems, `${name} input`),
        output: parseTypeText(outputRaw || 'String').ref,
        outputRaw,
        errors: asStringList(spec.errors),
        reads: asStringList(spec.reads),
        writes: asStringList(spec.writes),
        publishes: asStringList(spec.publishes),
        budget: {
            soql: Number(budget.soql ?? -1),
            dml: Number(budget.dml ?? -1),
            cpuMs: Number(budget.cpuMs ?? -1)
        },
        audience: audienceOf(callers, exposure, typeof spec.rest === 'string')
    };
    if (typeof budget.rows === 'number') {
        op.budget.rows = budget.rows;
    }
    if (typeof budget.heapKb === 'number') {
        op.budget.heapKb = budget.heapKb;
    }
    if (typeof spec.invocable === 'string') {
        op.invocable = spec.invocable;
    }
    if (spec.flowUsers !== undefined) {
        op.flowUsers = asStringList(spec.flowUsers);
    }
    if (typeof spec.rest === 'string') {
        op.rest = spec.rest;
    }
    return op;
}

function parseContract(file: string, doc: Raw, problems: Problem[]): Contract {
    const service = typeof doc.service === 'string' ? doc.service : '';
    const enums: EnumDef[] = Object.entries(asRecord(doc.enums)).map(([name, values]) => ({
        name,
        values: asStringList(values),
        source: file
    }));
    const types: TypeDef[] = Object.entries(asRecord(doc.types)).map(([name, spec]) => {
        const body = asRecord(spec);
        return {
            name,
            description: typeof body.description === 'string' ? body.description : '',
            fields: parseFields(body.fields, file, problems, name),
            source: file
        };
    });
    const errors: Record<string, string> = {};
    for (const [key, text] of Object.entries(asRecord(doc.errors))) {
        errors[key] = String(text);
    }
    const objects: Record<string, string> = {};
    for (const [alias, api] of Object.entries(asRecord(doc.objects))) {
        objects[alias] = String(api);
    }
    const parts: Part[] = Object.entries(asRecord(doc.parts)).map(([name, summary]) => ({
        name,
        summary: String(summary)
    }));
    if (parts.length === 0) {
        parts.push({ name: DEFAULT_PART, summary: typeof doc.summary === 'string' ? doc.summary.trim() : '' });
    }
    const defaultPart = parts[0]?.name ?? DEFAULT_PART;
    const operations = Object.entries(asRecord(doc.operations)).map(([name, spec]) =>
        parseOperation(service, defaultPart, name, asRecord(spec), file, problems)
    );
    const jobs: Job[] = Object.entries(asRecord(doc.jobs)).map(([name, spec]) => {
        const body = asRecord(spec);
        const job: Job = { name, schedule: String(body.schedule ?? ''), calls: String(body.calls ?? '') };
        if (typeof body.batchSize === 'number') {
            job.batchSize = body.batchSize;
        }
        return job;
    });
    const guards: Guard[] = Object.entries(asRecord(doc.guards)).map(([name, spec]) => {
        const body = asRecord(spec);
        const text = (value: unknown): string => (typeof value === 'string' ? value.trim() : '');
        return { name, object: text(body.object), error: text(body.error), summary: text(body.summary) };
    });
    const providers: Provider[] = Object.entries(asRecord(doc.providers)).map(([name, spec]) => {
        const body = asRecord(spec);
        const text = (value: unknown): string => (typeof value === 'string' ? value.trim() : '');
        const provider: Provider = {
            name,
            summary: text(body.summary),
            setting: text(body.setting),
            error: text(body.error),
            methods: Object.entries(asRecord(body.methods)).map(([methodName, methodSpec]) => {
                const method = asRecord(methodSpec);
                const returns = asRecord(method.returns);
                return {
                    name: methodName,
                    summary: text(method.summary),
                    params: Object.entries(asRecord(method.params)).map(([paramName, paramSpec]) => {
                        const param = asRecord(paramSpec);
                        return { name: paramName, type: text(param.type), description: text(param.description) };
                    }),
                    returns: { type: text(returns.type), description: text(returns.description) }
                };
            })
        };
        const where = `providers.${name}`;
        if (!/^PW_[A-Za-z]+$/.test(name) || name.length > 39) {
            problems.push({ file, message: `${where}: name it PW_<Words>, at most 39 characters` });
        }
        if (!/^PW_\w+__c$/.test(provider.setting)) {
            problems.push({ file, message: `${where}.setting: name the PW_Settings__mdt field (PW_..._c)` });
        }
        if (!(provider.error in errors) && !/^PW_Error_/.test(provider.error)) {
            problems.push({ file, message: `${where}.error: give the PW_Error_ label key the resolver throws` });
        }
        if (provider.summary === '' || provider.methods.length === 0) {
            problems.push({ file, message: `${where}: needs a summary and at least one method` });
        }
        for (const method of provider.methods) {
            const types = [...method.params.map((param) => param.type), method.returns.type];
            if (types.some((type) => !/^[A-Z][A-Za-z]*(<[A-Za-z, ]+>)?$/.test(type))) {
                problems.push({ file, message: `${where}.${method.name}: each type must be a plain Apex type` });
            }
        }
        return provider;
    });
    return {
        file,
        service,
        module: typeof doc.module === 'string' ? doc.module : '',
        folder: typeof doc.folder === 'string' ? doc.folder : '',
        summary: typeof doc.summary === 'string' ? doc.summary.trim() : '',
        access: asStringList(doc.access),
        parts,
        objects,
        enums,
        types,
        errors,
        operations,
        jobs,
        guards,
        providers
    };
}

function resolveRef(ref: TypeRef, set: ContractSet, file: string, where: string): TypeRef {
    if (ref.kind === 'list' || ref.kind === 'map') {
        return { kind: ref.kind, of: resolveRef(ref.of, set, file, where) };
    }
    if (ref.kind !== 'unknown') {
        return ref;
    }
    if (set.types.has(ref.name)) {
        return { kind: 'type', name: ref.name };
    }
    if (set.enums.has(ref.name)) {
        return { kind: 'enum', name: ref.name };
    }
    set.problems.push({ file, message: `${where}: unknown type ${ref.name}` });
    return ref;
}

/** The model's permission set API names, keyed by contract access name (`ChapterCoordinator`). */
function loadPermissionSets(root: string): Map<string, string> {
    const names = new Map<string, string>();
    const path = join(root, PERMISSION_SET_FILE);
    if (!existsSync(path)) {
        return names;
    }
    const sets = asRecord(asRecord(parse(readFileSync(path, 'utf8'))).permissionSets);
    for (const [alias, spec] of Object.entries(sets)) {
        const apiName = asRecord(spec).apiName;
        if (typeof apiName === 'string') {
            names.set(alias.charAt(0).toUpperCase() + alias.slice(1), apiName);
        }
    }
    return names;
}

/** True when an LWC or a Flow screen calls the operation, so it needs an `@AuraEnabled` method. */
export function hasAuraCaller(op: Operation): boolean {
    return op.exposure.includes('aura') && op.callers.some((caller) => AURA_CALLERS.includes(caller));
}

/** Reads every contract under `root/score/contracts` and resolves type names across files. */
export function loadContracts(root: string): ContractSet {
    const dir = join(root, CONTRACT_DIR);
    const files = readdirSync(dir)
        .filter((name) => name.endsWith('.yaml'))
        .sort();
    const set: ContractSet = {
        contracts: [],
        permissionSets: loadPermissionSets(root),
        types: new Map(),
        enums: new Map(),
        errors: new Map(),
        operations: new Map(),
        problems: []
    };
    const docs: Contract[] = [];
    for (const file of files) {
        const path = `${CONTRACT_DIR}/${file}`;
        let doc: unknown;
        try {
            doc = parse(readFileSync(join(dir, file), 'utf8'));
        } catch (error) {
            set.problems.push({ file: path, message: `YAML does not parse: ${(error as Error).message}` });
            continue;
        }
        const contract = parseContract(path, asRecord(doc), set.problems);
        docs.push(contract);
        for (const def of contract.types) {
            const prior = set.types.get(def.name);
            if (prior) {
                set.problems.push({ file: path, message: `type ${def.name} is already defined in ${prior.source}` });
            }
            set.types.set(def.name, def);
        }
        for (const def of contract.enums) {
            const prior = set.enums.get(def.name) ?? set.types.get(def.name);
            if (prior) {
                set.problems.push({
                    file: path,
                    message: `enum ${def.name} clashes with ${prior.name} in ${prior.source}`
                });
            }
            set.enums.set(def.name, def);
        }
        for (const [key, text] of Object.entries(contract.errors)) {
            const prior = set.errors.get(key);
            if (prior) {
                set.problems.push({ file: path, message: `error ${key} is already defined in ${prior.source}` });
            }
            set.errors.set(key, { text, source: path });
        }
        if (file !== COMMON_FILE) {
            set.contracts.push(contract);
        }
    }
    for (const contract of docs) {
        for (const def of contract.types) {
            for (const field of def.fields) {
                field.type = resolveRef(field.type, set, contract.file, `${def.name}.${field.name}`);
            }
        }
        for (const op of contract.operations) {
            for (const field of op.inputs) {
                field.type = resolveRef(field.type, set, contract.file, `${op.name} input ${field.name}`);
            }
            op.output = resolveRef(op.output, set, contract.file, `${op.name} output`);
            const prior = set.operations.get(op.key);
            if (prior) {
                set.problems.push({ file: contract.file, message: `operation ${op.key} is defined twice` });
            }
            set.operations.set(op.key, op);
        }
    }
    return set;
}

/** The named types a reference uses, directly or through lists and maps. */
export function namedTypes(ref: TypeRef): string[] {
    if (ref.kind === 'list' || ref.kind === 'map') {
        return namedTypes(ref.of);
    }
    return ref.kind === 'type' || ref.kind === 'enum' ? [ref.name] : [];
}

/** Every type and enum reachable from a set of operations, sorted by name. */
export function reachableTypes(set: ContractSet, ops: Operation[]): { types: TypeDef[]; enums: EnumDef[] } {
    const seen = new Set<string>();
    const queue: string[] = [];
    for (const op of ops) {
        for (const field of op.inputs) {
            queue.push(...namedTypes(field.type));
        }
        queue.push(...namedTypes(op.output));
    }
    while (queue.length > 0) {
        const name = queue.pop() as string;
        if (seen.has(name)) {
            continue;
        }
        seen.add(name);
        const def = set.types.get(name);
        if (def) {
            for (const field of def.fields) {
                queue.push(...namedTypes(field.type));
            }
        }
    }
    const names = [...seen].sort();
    return {
        types: names.filter((name) => set.types.has(name)).map((name) => set.types.get(name) as TypeDef),
        enums: names.filter((name) => set.enums.has(name)).map((name) => set.enums.get(name) as EnumDef)
    };
}

/** Lower camel case: `EventRegistration` to `eventRegistration`. */
export function lowerFirst(text: string): string {
    return text.charAt(0).toLowerCase() + text.slice(1);
}

/** `checkMyEligibility` to `check my eligibility`. */
export function humanize(text: string): string {
    return text
        .replace(/([a-z0-9])([A-Z])/g, '$1 $2')
        .replace(/([A-Z]+)([A-Z][a-z])/g, '$1 $2')
        .toLowerCase();
}
