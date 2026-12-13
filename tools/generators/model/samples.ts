// Turns sample rules into deterministic fixture records for React tests, and writes the sample data
// plan that the wave-2 sample data generator loads into orgs.
import { createHash } from 'node:crypto';
import type { FieldDef, Model, ObjectDef, SampleRule } from './model.ts';
import { ScoreError, allFields, compare, isComputed, isDataObject } from './model.ts';
import { generatedHeader } from './metadata.ts';
import { autoParentFields } from './validate.ts';
import { fieldLevel, permissionFieldName } from './access.ts';
import { Random, fnv } from './random.ts';
import { sampleResourceFiles } from './sampleResource.ts';

export const SAMPLE_PLAN_FILE = 'score/model/generated/sample-data-plan.json';
export const FIXTURE_TODAY = '2027-01-15';
export const FIXTURE_USER_ID = '005PW0000000001AAA';

export interface GeoValue {
    readonly latitude: number;
    readonly longitude: number;
}
export type FixtureValue = string | number | boolean | null | GeoValue;
export type FixtureRecord = Map<string, FixtureValue>;

const FIRST_NAMES = [
    'Ana',
    'Ben',
    'Carmen',
    'Dev',
    'Elena',
    'Femi',
    'Grace',
    'Hiro',
    'Iris',
    'Jamal',
    'Kara',
    'Luis',
    'Maya',
    'Noah',
    'Olu',
    'Priya',
    'Quinn',
    'Rosa',
    'Sam',
    'Tara',
    'Uma',
    'Victor',
    'Wen',
    'Ximena',
    'Yusuf',
    'Zoe'
];
const LAST_NAMES = [
    'Adams',
    'Baker',
    'Chen',
    'Diaz',
    'Evans',
    'Flores',
    'Garcia',
    'Hughes',
    'Ibrahim',
    'Johnson',
    'Kim',
    'Lopez',
    'Martin',
    'Nguyen',
    'Okafor',
    'Patel',
    'Reyes',
    'Smith',
    'Torres',
    'Walker'
];
const CITIES = ['Springfield', 'Riverton', 'Lakeside', 'Fairview', 'Oak Park', 'Milltown', 'Brookfield', 'Cedar Falls'];
const STATES = ['Illinois', 'Wisconsin', 'Indiana', 'Michigan', 'Iowa', 'Ohio'];
const STREETS = ['Oak St', 'Maple Ave', 'Main St', 'Elm St', 'Park Rd', 'River Dr', 'Hill St', 'Lake Ave'];
const COMPANIES = [
    'Northwind Foods',
    'Bluebird Bank',
    'Riverbend Health',
    'Summit Tools',
    'Brightway Energy',
    'Cedar Street Bakery',
    'Lakeview Insurance',
    'Harbor Logistics'
];
const SENTENCES = [
    'Bring closed-toe shoes and a water bottle.',
    'We sort donated food into boxes for local families.',
    'Park in the north lot and use the side door.',
    'Ask for the shift lead at the front desk.',
    'Thanks for helping our neighbors this week.',
    'Gloves and vests are provided on site.',
    'The team packed more boxes than planned.',
    'Please check in at the kiosk when you arrive.',
    'Volunteers greet guests and hand out meal kits.',
    'We will meet by the garden shed at nine.'
];
const WORDS = ['garden', 'pantry', 'tutor', 'meals', 'boxes', 'shelter', 'park', 'drive', 'books', 'coats'];
const TIME_ZONES = ['America/Chicago', 'America/New_York', 'America/Denver', 'America/Los_Angeles'];
const USER_AGENTS = [
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/605.1.15',
    'Mozilla/5.0 (Linux; Android 15) Chrome/130.0 Mobile Safari/537.36',
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Edge/130.0',
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) Safari/605.1.15'
];
const AREA_CODES = ['312', '773', '608', '414', '317', '616'];
const ID_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ012345';
const KNOWN_PREFIXES: Readonly<Record<string, string>> = {
    Account: '001',
    Contact: '003',
    User: '005',
    Campaign: '701'
};
const DAY_MS = 86_400_000;
const HOUR_MS = 3_600_000;
const MINUTE_MS = 60_000;

function pair(rule: SampleRule, key: string, fallback: readonly [number, number]): readonly [number, number] {
    const value = rule[key];
    if (Array.isArray(value) && value.length === 2 && typeof value[0] === 'number' && typeof value[1] === 'number') {
        return [value[0], value[1]];
    }
    return fallback;
}

function num(rule: SampleRule, key: string, fallback: number): number {
    const value = rule[key];
    return typeof value === 'number' ? value : fallback;
}

function strings(rule: SampleRule, key: string): string[] | undefined {
    const value = rule[key];
    return Array.isArray(value) ? value.map((item) => String(item)) : undefined;
}

function numbers(rule: SampleRule, key: string): number[] | undefined {
    const value = rule[key];
    return Array.isArray(value) && value.every((item) => typeof item === 'number') ? (value as number[]) : undefined;
}

function nestedRule(rule: SampleRule, key: string): SampleRule | undefined {
    const value = rule[key];
    if (typeof value === 'object' && value !== null && !Array.isArray(value) && 'kind' in value) {
        return value as SampleRule;
    }
    return undefined;
}

function isoDate(ms: number): string {
    return new Date(ms).toISOString().slice(0, 10);
}

function isoDateTime(ms: number): string {
    return new Date(ms).toISOString();
}

const TODAY_MS = Date.parse(`${FIXTURE_TODAY}T00:00:00.000Z`);

/** Builds an 18-character Salesforce-style Id with a correct case checksum. */
export function fixtureId(prefix: string, index: number): string {
    const base = `${prefix}PW${String(index).padStart(10, '0')}`;
    let suffix = '';
    for (let chunk = 0; chunk < 3; chunk += 1) {
        let bits = 0;
        for (let offset = 0; offset < 5; offset += 1) {
            const char = base.charAt(chunk * 5 + offset);
            if (char >= 'A' && char <= 'Z') {
                bits += 1 << offset;
            }
        }
        suffix += ID_ALPHABET.charAt(bits);
    }
    return base + suffix;
}

/** A stable three-character key prefix per object for fixture Ids. */
export function keyPrefixes(model: Model): Map<string, string> {
    const prefixes = new Map<string, string>(Object.entries(KNOWN_PREFIXES));
    const used = new Set(prefixes.values());
    const digits = '0123456789';
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    for (const object of model.objects) {
        if (prefixes.has(object.apiName)) {
            continue;
        }
        let seed = fnv(object.apiName);
        let prefix = `a${digits.charAt(seed % 10)}${letters.charAt(Math.floor(seed / 10) % 26)}`;
        while (used.has(prefix)) {
            seed += 7;
            prefix = `a${digits.charAt(seed % 10)}${letters.charAt(Math.floor(seed / 10) % 26)}`;
        }
        used.add(prefix);
        prefixes.set(object.apiName, prefix);
    }
    return prefixes;
}

interface Context {
    readonly object: ObjectDef;
    readonly index: number;
    readonly record: FixtureRecord;
    readonly random: Random;
    readonly fixtures: ReadonlyMap<string, readonly FixtureRecord[]>;
    readonly previous: readonly FixtureRecord[];
}

function coerce(field: FieldDef | undefined, value: FixtureValue): FixtureValue {
    if (value === null || field === undefined) {
        return field?.type === 'Checkbox' ? false : value;
    }
    const numeric = ['Number', 'Currency', 'Percent'].includes(field.type) || field.formulaType === 'Number';
    if (numeric && typeof value !== 'object') {
        const factor = 10 ** (field.scale ?? 0);
        return Math.round(Number(value) * factor) / factor;
    }
    if (field.type === 'Checkbox') {
        return value === true || value === 'true';
    }
    if (typeof value === 'string' && field.length !== undefined && value.length > field.length) {
        return value.slice(0, field.length);
    }
    return value;
}

function chooseParent(target: string, rule: SampleRule, context: Context): FixtureValue {
    if (target === 'User') {
        return FIXTURE_USER_ID;
    }
    const candidates = target === context.object.apiName ? context.previous : (context.fixtures.get(target) ?? []);
    if (candidates.length === 0) {
        return null;
    }
    const chosen =
        rule['strategy'] === 'spread'
            ? candidates[context.index % candidates.length]
            : candidates[Math.floor(context.random.next() * candidates.length)];
    return chosen?.get('Id') ?? null;
}

function picklistOptions(field: FieldDef | undefined, rule: SampleRule): string[] {
    return strings(rule, 'values') ?? field?.values.map((value) => value.value) ?? [];
}

function textValue(kind: string, rule: SampleRule, context: Context): FixtureValue {
    const random = context.random;
    const n = context.index + 1;
    switch (kind) {
        case 'firstName':
            return random.pick(FIRST_NAMES);
        case 'lastName':
            return random.pick(LAST_NAMES);
        case 'fullName':
            return `${random.pick(FIRST_NAMES)} ${random.pick(LAST_NAMES)}`;
        case 'email':
            return `${random.pick(FIRST_NAMES)}.${random.pick(LAST_NAMES)}${n}@example.org`.toLowerCase();
        case 'phone':
            return `(${random.pick(AREA_CODES)}) 555-01${String(random.int(0, 99)).padStart(2, '0')}`;
        case 'street':
            return `${random.int(100, 9899)} ${random.pick(STREETS)}`;
        case 'city':
            return random.pick(CITIES);
        case 'state':
            return random.pick(STATES);
        case 'postalCode':
            return String(random.int(60000, 60999));
        case 'country':
            return 'United States';
        case 'company':
            return random.pick(COMPANIES);
        case 'sentence':
            return random.pick(SENTENCES);
        case 'paragraph':
            return `${random.pick(SENTENCES)} ${random.pick(SENTENCES)} ${random.pick(SENTENCES)}`;
        case 'words':
            return `${random.pick(WORDS)} ${random.pick(WORDS)}`;
        case 'url':
            return `https://example.org/${random.pick(WORDS)}`;
        case 'ip':
            return `192.0.2.${random.int(1, 254)}`;
        case 'userAgent':
            return random.pick(USER_AGENTS);
        case 'timeZone':
            return random.pick(TIME_ZONES);
        case 'pattern':
            return String(rule['pattern'] ?? '').replace(/\{n\}/g, String(n));
        default:
            return undefinedKind(kind);
    }
}

function undefinedKind(kind: string): never {
    throw new ScoreError(`no fixture generator for sample kind "${kind}"`);
}

function timeValue(kind: string, rule: SampleRule, context: Context, field: FieldDef | undefined): FixtureValue {
    const random = context.random;
    if (kind === 'date') {
        const [from, to] = pair(rule, 'days', [-30, 30]);
        return isoDate(TODAY_MS + random.int(from, to) * DAY_MS);
    }
    if (kind === 'datetime') {
        const [from, to] = pair(rule, 'days', [-30, 30]);
        const [startHour, endHour] = pair(rule, 'hours', [9, 17]);
        const minutes = random.pick([0, 30]);
        return isoDateTime(
            TODAY_MS + random.int(from, to) * DAY_MS + random.int(startHour, endHour) * HOUR_MS + minutes * MINUTE_MS
        );
    }
    if (kind === 'time') {
        const [startHour, endHour] = pair(rule, 'hours', [8, 17]);
        return `${String(random.int(startHour, endHour)).padStart(2, '0')}:00:00.000Z`;
    }
    const fromValue = context.record.get(String(rule['from'] ?? ''));
    if (typeof fromValue !== 'string') {
        return null;
    }
    const unit = rule['minutes'] !== undefined ? MINUTE_MS : rule['hours'] !== undefined ? HOUR_MS : DAY_MS;
    const key = unit === MINUTE_MS ? 'minutes' : unit === HOUR_MS ? 'hours' : 'days';
    const [from, to] = pair(rule, key, [1, 1]);
    const shift = random.int(from, to) * unit;
    if (/^\d\d:\d\d/.test(fromValue)) {
        const minutes =
            (Number(fromValue.slice(0, 2)) * 60 + Number(fromValue.slice(3, 5)) + shift / MINUTE_MS) % (24 * 60);
        const hh = String(Math.floor(minutes / 60)).padStart(2, '0');
        const mm = String(minutes % 60).padStart(2, '0');
        return `${hh}:${mm}:00.000Z`;
    }
    const base = fromValue.length === 10 ? Date.parse(`${fromValue}T00:00:00.000Z`) : Date.parse(fromValue);
    const result = base + shift;
    return field?.type === 'Date' ? isoDate(result) : isoDateTime(result);
}

function choiceValue(kind: string, rule: SampleRule, context: Context, field: FieldDef | undefined): FixtureValue {
    const random = context.random;
    switch (kind) {
        case 'pick':
            return random.weighted(picklistOptions(field, rule), numbers(rule, 'weights'));
        case 'picks': {
            const options = picklistOptions(field, rule);
            const count = random.int(1, Math.min(num(rule, 'max', 2), options.length));
            const chosen = new Set<string>();
            while (chosen.size < count) {
                chosen.add(random.pick(options));
            }
            return options.filter((option) => chosen.has(option)).join(';');
        }
        case 'list': {
            const values = strings(rule, 'values') ?? [];
            return rule['unique'] === true ? (values[context.index % values.length] ?? null) : random.pick(values);
        }
        case 'const':
            return (rule['value'] as FixtureValue | undefined) ?? null;
        case 'bool':
            return random.next() < num(rule, 'p', 0.5);
        case 'number': {
            const min = num(rule, 'min', 0);
            const max = num(rule, 'max', 10);
            const factor = 10 ** num(rule, 'scale', 0);
            return Math.round((min + random.next() * (max - min)) * factor) / factor;
        }
        case 'sequence':
            return context.index + 1;
        case 'code': {
            const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
            let code = '';
            for (let index = 0; index < num(rule, 'length', 8); index += 1) {
                code += alphabet.charAt(random.int(0, alphabet.length - 1));
            }
            return code;
        }
        case 'digest':
            return createHash('sha256')
                .update(`${context.object.apiName}:${field?.apiName ?? ''}:${context.index}`)
                .digest('hex');
        case 'geo':
            return {
                latitude: Math.round((41.8 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6,
                longitude: Math.round((-87.7 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6
            };
        default:
            return undefinedKind(kind);
    }
}

const TEXT_KINDS = new Set([
    'firstName',
    'lastName',
    'fullName',
    'email',
    'phone',
    'street',
    'city',
    'state',
    'postalCode',
    'country',
    'company',
    'sentence',
    'paragraph',
    'words',
    'url',
    'ip',
    'userAgent',
    'timeZone',
    'pattern'
]);
const TIME_KINDS = new Set(['date', 'datetime', 'time', 'offset']);
const DEFERRED_KINDS = new Set(['difference', 'ageBelow']);
/**
 * Rules only the sample data tool can follow, because they look at other records (households, a
 * contact's age, a parent's field) or at the load itself. React fixtures leave these fields blank,
 * except byAge, which fixtures fill with its adult rule.
 */
const PLAN_ONLY_KINDS = new Set(['household', 'guardian', 'copy', 'sampleKey']);

/** Generates one value, or returns undefined when the value is filled in a later pass. */
function generate(rule: SampleRule, context: Context, field: FieldDef | undefined): FixtureValue | undefined {
    const blank = num(rule, 'blank', 0);
    if (blank > 0 && context.random.next() < blank) {
        return null;
    }
    const kind = rule.kind;
    if (kind === 'blank') {
        return null;
    }
    if (kind === 'derived') {
        const inner = nestedRule(rule, 'fixture');
        if (field?.type === 'Rollup' || inner === undefined || DEFERRED_KINDS.has(inner.kind)) {
            return undefined;
        }
        return generate(inner, context, field);
    }
    if (DEFERRED_KINDS.has(kind)) {
        return undefined;
    }
    if (PLAN_ONLY_KINDS.has(kind)) {
        return null;
    }
    if (kind === 'byAge') {
        const adult = nestedRule(rule, 'adult');
        return adult === undefined ? null : generate(adult, context, field);
    }
    if (kind === 'parent') {
        return chooseParent(field?.referenceTo ?? '', rule, context);
    }
    if (kind === 'currentUser') {
        return FIXTURE_USER_ID;
    }
    if (TEXT_KINDS.has(kind)) {
        return textValue(kind, rule, context);
    }
    if (TIME_KINDS.has(kind)) {
        return timeValue(kind, rule, context, field);
    }
    return choiceValue(kind, rule, context, field);
}

/** Objects ordered so every parent comes before its children (self-references aside). */
export function parentOrder(model: Model, objects: readonly ObjectDef[]): ObjectDef[] {
    const names = new Set(objects.map((object) => object.apiName));
    const ordered: ObjectDef[] = [];
    const state = new Map<string, 'visiting' | 'done'>();
    const visit = (object: ObjectDef, path: readonly string[]): void => {
        const current = state.get(object.apiName);
        if (current === 'done') {
            return;
        }
        if (current === 'visiting') {
            throw new ScoreError(`sample parents loop: ${[...path, object.apiName].join(' -> ')}`);
        }
        state.set(object.apiName, 'visiting');
        for (const parent of sampleParents(object)) {
            const target = model.byName.get(parent);
            if (target !== undefined && names.has(parent) && parent !== object.apiName) {
                visit(target, [...path, object.apiName]);
            }
        }
        state.set(object.apiName, 'done');
        ordered.push(object);
    };
    for (const object of [...objects].sort((a, b) => compare(a.apiName, b.apiName))) {
        visit(object, []);
    }
    return ordered;
}

/** The objects a sample record points at, from parent rules and auto-created parents. */
export function sampleParents(object: ObjectDef): string[] {
    const parents = new Set<string>();
    for (const field of allFields(object)) {
        if (field.referenceTo !== undefined && field.sample?.kind === 'parent') {
            parents.add(field.referenceTo);
        }
    }
    for (const field of autoParentFields(object)) {
        parents.add(field.referenceTo ?? '');
    }
    parents.delete('User');
    return [...parents].sort(compare);
}

function nameValue(object: ObjectDef, context: Context): FixtureValue {
    const name = object.nameField;
    const n = context.index + 1;
    if (name?.type === 'AutoNumber') {
        return (name.format ?? '{0}').replace(/\{(0+)\}/, (_match, zeros: string) =>
            String(n).padStart(zeros.length, '0')
        );
    }
    if (object.nameSample !== undefined) {
        return generate(object.nameSample, context, undefined) ?? `${object.label} ${n}`;
    }
    return `${object.label} ${n}`;
}

function rollupValue(
    model: Model,
    object: ObjectDef,
    field: FieldDef,
    record: FixtureRecord,
    all: ReadonlyMap<string, readonly FixtureRecord[]>
): FixtureValue {
    const rollup = field.rollup;
    const child = rollup === undefined ? undefined : model.byName.get(rollup.child);
    if (rollup === undefined || child === undefined) {
        return null;
    }
    const link = child.fields.find(
        (candidate) => candidate.type === 'MasterDetail' && candidate.referenceTo === object.apiName
    );
    const rows = (all.get(child.apiName) ?? []).filter(
        (row) =>
            link !== undefined &&
            row.get(link.apiName) === record.get('Id') &&
            [...rollup.where.entries()].every(([filterField, values]) => values.includes(String(row.get(filterField))))
    );
    if (rollup.op === 'count') {
        return rows.length;
    }
    const amounts = rows
        .map((row) => row.get(rollup.field ?? ''))
        .filter((value): value is number => typeof value === 'number');
    if (rollup.op === 'sum') {
        return Math.round(amounts.reduce((sum, value) => sum + value, 0) * 100) / 100;
    }
    if (amounts.length === 0) {
        return null;
    }
    return rollup.op === 'min' ? Math.min(...amounts) : Math.max(...amounts);
}

function deferredValue(rule: SampleRule, record: FixtureRecord): FixtureValue {
    if (rule.kind === 'ageBelow') {
        const birth = record.get(String(rule['field'] ?? ''));
        if (typeof birth !== 'string') {
            return false;
        }
        const years = num(rule, 'years', 18);
        const limit = new Date(Date.parse(`${birth}T00:00:00.000Z`));
        limit.setUTCFullYear(limit.getUTCFullYear() + years);
        return limit.getTime() > TODAY_MS;
    }
    const [first, second] = strings(rule, 'of') ?? [];
    const a = record.get(first ?? '');
    const b = record.get(second ?? '');
    if (typeof a !== 'number' || typeof b !== 'number') {
        return null;
    }
    return Math.max(num(rule, 'min', Number.NEGATIVE_INFINITY), a - b);
}

/** Builds fixture records for every data object that asks for fixtures, keyed by object API name. */
export function buildFixtures(model: Model): Map<string, FixtureRecord[]> {
    const prefixes = keyPrefixes(model);
    const objects = parentOrder(
        model,
        model.objects.filter((object) => isDataObject(object) && object.fixtureCount > 0)
    );
    const fixtures = new Map<string, FixtureRecord[]>();
    for (const object of objects) {
        const random = new Random(`fixtures:${object.apiName}`);
        const records: FixtureRecord[] = [];
        for (let index = 0; index < object.fixtureCount; index += 1) {
            const record: FixtureRecord = new Map();
            record.set('Id', fixtureId(prefixes.get(object.apiName) ?? 'a00', index + 1));
            const context: Context = { object, index, record, random, fixtures, previous: records };
            if (object.kind !== 'standard' || object.apiName !== 'Account') {
                record.set('Name', nameValue(object, context));
            }
            if (object.sharing !== 'ControlledByParent') {
                record.set('OwnerId', FIXTURE_USER_ID);
            }
            for (const field of allFields(object)) {
                const value = field.sample === undefined ? null : generate(field.sample, context, field);
                if (value !== undefined) {
                    record.set(field.apiName, coerce(field, value));
                }
            }
            if (object.apiName === 'Contact') {
                record.set(
                    'Name',
                    `${String(record.get('FirstName') ?? '')} ${String(record.get('LastName') ?? '')}`.trim()
                );
            }
            records.push(record);
        }
        fixtures.set(object.apiName, records);
    }
    for (const object of objects) {
        for (const record of fixtures.get(object.apiName) ?? []) {
            for (const field of object.fields.filter((candidate) => candidate.type === 'Rollup')) {
                record.set(field.apiName, rollupValue(model, object, field, record, fixtures));
            }
        }
    }
    for (const object of objects) {
        for (const record of fixtures.get(object.apiName) ?? []) {
            for (const field of allFields(object)) {
                const inner =
                    field.sample === undefined
                        ? undefined
                        : field.sample.kind === 'derived'
                          ? nestedRule(field.sample, 'fixture')
                          : field.sample;
                if (inner !== undefined && DEFERRED_KINDS.has(inner.kind)) {
                    record.set(field.apiName, coerce(field, deferredValue(inner, record)));
                } else if (!record.has(field.apiName)) {
                    record.set(field.apiName, coerce(field, null));
                }
            }
        }
    }
    return fixtures;
}

function planField(field: FieldDef, writable: boolean): Record<string, unknown> {
    return {
        apiName: field.apiName,
        type: field.type,
        ...(field.length === undefined ? {} : { length: field.length }),
        ...(field.precision === undefined ? {} : { precision: field.precision }),
        ...(field.scale === undefined ? {} : { scale: field.scale }),
        required: field.required,
        ...(field.unique ? { unique: true } : {}),
        ...(field.referenceTo === undefined ? {} : { referenceTo: field.referenceTo }),
        ...(field.values.length === 0 ? {} : { values: field.values.map((value) => value.value) }),
        ...(field.systemManaged ? { systemManaged: true } : {}),
        ...(writable ? {} : { writable: false }),
        rule: writable ? (field.sample ?? { kind: 'blank' }) : { kind: 'blank' }
    };
}

/**
 * The sample data plan: objects in load order with counts and a rule per settable field. A field no
 * Portwood permission set can edit (digests, Apex-only and system-managed fields) is always blank:
 * the loader works as a Portwood admin and could not set it.
 */
export function sampleFiles(model: Model): Map<string, string> {
    const writable = (object: ObjectDef, field: FieldDef): boolean =>
        permissionFieldName(object, field) === undefined ||
        model.permissionSets.some((permissionSet) => fieldLevel(object, field, permissionSet) === 'edit');
    const objects = parentOrder(
        model,
        model.objects.filter((object) => isDataObject(object) && object.sampleCount > 0)
    );
    const plan = {
        _generated: generatedHeader('score/model/*.yaml'),
        version: 1,
        notes: [
            'Load objects in the order listed; every parent comes first.',
            'date, datetime, and offset rules count days and hours from the day the data is loaded.',
            'blank is the chance a value is left empty; derived values are set by Portwood jobs, formulas, or rollups.',
            'currentUser means the user running the load.',
            "sampleKey is the loader's own key for the record (PW_Seed_Ref__c, External ID): upsert on it, and find the records to remove by it.",
            'household puts about `share` of contacts in household Accounts of `size` people, named by `accountName`; the Account gets `accountFlag` and the first adult gets `managerFlag`. With `solo: true` everyone else gets a household Account of their own and manages it.',
            'guardian is set only for a minor (younger than `minorBelow` years by `birthdate`): the adult who manages their household, else an adult made earlier.',
            'byAge follows the `minor` rule when the Contact in the `contact` field is younger than `minorBelow` years, else the `adult` rule.',
            'copy takes the value of `field` from the record the `from` lookup points at.',
            "unique lists lookup fields whose values together never repeat (a join object's pair); fixedCount objects keep their count at every size.",
            'writable: false marks a field no Portwood permission set can edit; its rule is always blank.'
        ],
        objects: objects.map((object) => ({
            apiName: object.apiName,
            area: object.area,
            label: object.label,
            count: object.sampleCount,
            ...(object.sampleFixed ? { fixedCount: true } : {}),
            ...(object.sampleUnique.length === 0 ? {} : { unique: object.sampleUnique }),
            dependsOn: sampleParents(object).filter((parent) => parent !== object.apiName),
            name:
                object.nameField === undefined
                    ? { type: 'Standard' }
                    : {
                          type: object.nameField.type,
                          ...(object.nameField.format === undefined ? {} : { format: object.nameField.format }),
                          ...(object.nameSample === undefined ? {} : { rule: object.nameSample })
                      },
            fields: allFields(object)
                .filter((field) => !isComputed(field))
                .map((field) => planField(field, writable(object, field)))
        }))
    };
    return new Map([[SAMPLE_PLAN_FILE, `${JSON.stringify(plan, null, 2)}\n`], ...sampleResourceFiles(plan)]);
}
