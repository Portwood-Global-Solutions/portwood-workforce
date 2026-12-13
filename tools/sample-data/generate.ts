// Turns the sample-data plan into records. Deterministic: the same plan, seed, size, day, and time
// zone always give the same records. References between records are kept as reference Ids
// (`ContactRef12`) until load time, when the loader swaps in the real record Ids.

import { createHash } from 'node:crypto';
import type { Plan, PlanField, PlanObject, PlanRule } from './plan.ts';
import { Streams } from './random.ts';
import type { Random } from './random.ts';
import type { Size } from './sizes.ts';
import { applyStoryAfter, applyStoryBefore } from './story.ts';
import {
    AREA_CODES,
    CODE_ALPHABET,
    COMPANIES,
    FIRST_NAMES,
    IP_PREFIXES,
    LAST_NAMES,
    SENTENCES,
    STATES,
    STREETS,
    TIME_ZONES,
    TOWNS,
    USER_AGENTS
} from './words.ts';

export type Scalar = string | number | boolean;

export interface GenRecord {
    readonly ref: string;
    readonly type: string;
    readonly index: number;
    /** Field values, without references. */
    readonly values: Map<string, Scalar>;
    /** Reference fields: field name to the reference Id of the target record. */
    readonly refs: Map<string, string>;
    /** Fields that take the Id of the user who runs the load. */
    readonly userFields: Set<string>;
    /** Made by the story rather than by a plan rule. */
    readonly fromStory: boolean;
    /** 0 for records with no references, otherwise one more than the deepest record they point at. */
    depth: number;
}

export interface GenerateOptions {
    readonly plan: Plan;
    readonly counts: ReadonlyMap<string, number>;
    readonly seed: string;
    readonly size: Size;
    /** The load day, YYYY-MM-DD. Date rules count from it. */
    readonly today: string;
    /** IANA time zone the date-time hours are in (the loading user's zone). */
    readonly timeZone: string;
}

export interface Dataset {
    readonly seed: string;
    readonly size: Size;
    readonly today: string;
    readonly timeZone: string;
    readonly records: GenRecord[];
    readonly byType: Map<string, GenRecord[]>;
    readonly byRef: Map<string, GenRecord>;
    /** Object API names in plan order. */
    readonly types: string[];
}

export const DAY_MS = 86_400_000;
export const HOUR_MS = 3_600_000;
export const MINUTE_MS = 60_000;
const NUMERIC_TYPES = new Set(['Number', 'Currency', 'Percent']);

const formatters = new Map<string, Intl.DateTimeFormat>();

function zoneOffsetMs(utcMs: number, timeZone: string): number {
    let formatter = formatters.get(timeZone);
    if (formatter === undefined) {
        formatter = new Intl.DateTimeFormat('en-US', {
            timeZone,
            hourCycle: 'h23',
            year: 'numeric',
            month: '2-digit',
            day: '2-digit',
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit'
        });
        formatters.set(timeZone, formatter);
    }
    const parts = formatter.formatToParts(new Date(utcMs));
    const part = (type: string): number => Number(parts.find((entry) => entry.type === type)?.value ?? 0);
    const asUtc = Date.UTC(part('year'), part('month') - 1, part('day'), part('hour'), part('minute'), part('second'));
    return asUtc - utcMs;
}

/** The UTC instant of a wall-clock time on a day in a time zone. */
export function localToUtc(dayMs: number, hour: number, minute: number, timeZone: string): number {
    const guess = dayMs + hour * HOUR_MS + minute * MINUTE_MS;
    const first = guess - zoneOffsetMs(guess, timeZone);
    const second = guess - zoneOffsetMs(first, timeZone);
    return second;
}

export function isoDate(ms: number): string {
    return new Date(ms).toISOString().slice(0, 10);
}

export function isoDateTime(ms: number): string {
    return new Date(ms).toISOString();
}

function pair(rule: PlanRule, key: string): readonly [number, number] | undefined {
    const value = rule[key];
    if (Array.isArray(value) && value.length === 2 && typeof value[0] === 'number' && typeof value[1] === 'number') {
        return [value[0], value[1]];
    }
    return undefined;
}

function num(rule: PlanRule, key: string, fallback: number): number {
    const value = rule[key];
    return typeof value === 'number' ? value : fallback;
}

function strings(rule: PlanRule, key: string): string[] | undefined {
    const value = rule[key];
    return Array.isArray(value) ? value.map(String) : undefined;
}

function numbers(rule: PlanRule, key: string): number[] | undefined {
    const value = rule[key];
    return Array.isArray(value) && value.every((item) => typeof item === 'number') ? (value as number[]) : undefined;
}

/** Builds records for one run. Also the API the story uses to read and change them. */
export class Generator {
    readonly options: GenerateOptions;
    readonly dataset: Dataset;
    readonly todayMs: number;
    /** Noon today in the load time zone: records before it are in the past. */
    readonly nowMs: number;
    private readonly streams: Streams;
    private readonly used = new Map<string, Set<string>>();

    constructor(options: GenerateOptions) {
        this.options = options;
        this.streams = new Streams(options.seed);
        this.todayMs = Date.parse(`${options.today}T00:00:00.000Z`);
        this.nowMs = localToUtc(this.todayMs, 12, 0, options.timeZone);
        this.dataset = {
            seed: options.seed,
            size: options.size,
            today: options.today,
            timeZone: options.timeZone,
            records: [],
            byType: new Map(),
            byRef: new Map(),
            types: options.plan.objects.map((object) => object.apiName)
        };
    }

    random(key: string): Random {
        return this.streams.get(key);
    }

    recordsOf(type: string): GenRecord[] {
        let list = this.dataset.byType.get(type);
        if (list === undefined) {
            list = [];
            this.dataset.byType.set(type, list);
        }
        return list;
    }

    /** Adds an empty record of a type and returns it. */
    newRecord(type: string, fromStory = false): GenRecord {
        const list = this.recordsOf(type);
        const record: GenRecord = {
            ref: `${type}Ref${list.length + 1}`,
            type,
            index: list.length,
            values: new Map(),
            refs: new Map(),
            userFields: new Set(),
            fromStory,
            depth: 0
        };
        list.push(record);
        this.dataset.records.push(record);
        this.dataset.byRef.set(record.ref, record);
        return record;
    }

    get(ref: string | undefined): GenRecord | undefined {
        return ref === undefined ? undefined : this.dataset.byRef.get(ref);
    }

    /** A date-time string: a day offset from today at a wall-clock time in the load time zone. */
    dateTime(dayOffset: number, hour: number, minute: number): string {
        return isoDateTime(localToUtc(this.todayMs + dayOffset * DAY_MS, hour, minute, this.options.timeZone));
    }

    date(dayOffset: number): string {
        return isoDate(this.todayMs + dayOffset * DAY_MS);
    }

    /** Age in whole years today for a YYYY-MM-DD birthdate. */
    ageOf(birthdate: Scalar | undefined): number | undefined {
        if (typeof birthdate !== 'string') {
            return undefined;
        }
        const born = new Date(`${birthdate}T00:00:00.000Z`);
        const today = new Date(this.todayMs);
        let age = today.getUTCFullYear() - born.getUTCFullYear();
        const before =
            today.getUTCMonth() < born.getUTCMonth() ||
            (today.getUTCMonth() === born.getUTCMonth() && today.getUTCDate() < born.getUTCDate());
        if (before) {
            age -= 1;
        }
        return age;
    }

    /** Makes a value unique within a field, retrying the maker until it is new. */
    unique(key: string, make: (attempt: number) => string): string {
        let used = this.used.get(key);
        if (used === undefined) {
            used = new Set();
            this.used.set(key, used);
        }
        for (let attempt = 0; attempt < 1000; attempt += 1) {
            const value = make(attempt);
            if (!used.has(value)) {
                used.add(value);
                return value;
            }
        }
        throw new Error(`Could not make a unique value for ${key}.`);
    }

    digest(key: string, index: number): string {
        return createHash('sha256').update(`${this.options.seed}|${key}|${index}`).digest('hex');
    }

    run(): Dataset {
        for (const object of this.options.plan.objects) {
            applyStoryBefore(this, object.apiName);
            const count = this.options.counts.get(object.apiName) ?? 0;
            for (let index = 0; index < count; index += 1) {
                const record = this.newRecord(object.apiName);
                this.fill(object, record);
                applyStoryAfter(this, record);
            }
        }
        this.computeDepths();
        return this.dataset;
    }

    private fill(object: PlanObject, record: GenRecord): void {
        const rule = object.name.rule;
        if (object.name.type === 'Text' && rule !== undefined) {
            const value = this.nameValue(object, rule, record);
            if (value !== undefined) {
                record.values.set('Name', value);
            }
        }
        const offsets: PlanField[] = [];
        for (const field of object.fields) {
            if (field.rule.kind === 'offset') {
                offsets.push(field);
            } else {
                this.fillField(object, field, record);
            }
        }
        for (const field of offsets) {
            this.fillField(object, field, record);
        }
    }

    private nameValue(object: PlanObject, rule: PlanRule, record: GenRecord): string | undefined {
        const values = strings(rule, 'values');
        if (rule.kind === 'list' && values !== undefined && values.length > 0) {
            const base = values[record.index % values.length] as string;
            const round = Math.floor(record.index / values.length);
            return round === 0 ? base : `${base} ${round + 1}`;
        }
        if (rule.kind === 'pattern') {
            return String(rule['pattern'] ?? '').replace(/\{n\}/g, String(record.index + 1));
        }
        const value = this.value(object, { apiName: 'Name', type: 'Text', required: true, rule }, rule, record);
        return typeof value === 'string' ? value : undefined;
    }

    private fillField(object: PlanObject, field: PlanField, record: GenRecord): void {
        const rule = field.rule;
        const random = this.random(`${object.apiName}.${field.apiName}`);
        const covered = this.coverage(field, record.index);
        if (covered !== undefined) {
            record.values.set(field.apiName, covered);
            return;
        }
        const blank = num(rule, 'blank', 0);
        if (blank > 0 && random.chance(blank)) {
            return;
        }
        if (rule.kind === 'blank' || rule.kind === 'derived') {
            return;
        }
        if (rule.kind === 'currentUser') {
            record.userFields.add(field.apiName);
            return;
        }
        if (rule.kind === 'parent') {
            const target = this.chooseParent(field, rule, record, random);
            if (target !== undefined) {
                record.refs.set(field.apiName, target);
            }
            return;
        }
        if (rule.kind === 'geo') {
            const base = field.apiName.replace(/__c$/, '');
            record.values.set(`${base}__Latitude__s`, Math.round((41.8 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6);
            record.values.set(`${base}__Longitude__s`, Math.round((-87.7 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6);
            return;
        }
        const value = this.value(object, field, rule, record);
        if (value !== undefined) {
            record.values.set(field.apiName, this.coerce(field, value));
        }
    }

    /** The first records take each picklist value in turn, so every status shows up at least once. */
    private coverage(field: PlanField, index: number): string | undefined {
        if (field.rule.kind !== 'pick' || field.values === undefined || field.systemManaged === true) {
            return undefined;
        }
        const weights = numbers(field.rule, 'weights');
        const values = field.values.filter((_, position) => weights === undefined || (weights[position] ?? 0) > 0);
        return values[index];
    }

    private chooseParent(field: PlanField, rule: PlanRule, record: GenRecord, random: Random): string | undefined {
        const target = field.referenceTo;
        if (target === undefined) {
            return undefined;
        }
        let candidates = this.dataset.byType.get(target) ?? [];
        if (target === record.type) {
            // A record may only point at an earlier record of its own type, so there are no loops.
            candidates = candidates.slice(0, record.index);
        }
        if (candidates.length === 0) {
            return undefined;
        }
        const chosen =
            rule['strategy'] === 'spread' ? candidates[record.index % candidates.length] : random.pick(candidates);
        return chosen?.ref;
    }

    private coerce(field: PlanField, value: Scalar): Scalar {
        if (NUMERIC_TYPES.has(field.type)) {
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

    private value(object: PlanObject, field: PlanField, rule: PlanRule, record: GenRecord): Scalar | undefined {
        const key = `${object.apiName}.${field.apiName}`;
        const random = this.random(key);
        const n = record.index + 1;
        switch (rule.kind) {
            case 'firstName':
                return random.pick(FIRST_NAMES);
            case 'lastName':
                return random.pick(LAST_NAMES);
            case 'fullName':
                return `${random.pick(FIRST_NAMES)} ${random.pick(LAST_NAMES)}`;
            case 'email':
                return `${random.pick(FIRST_NAMES)}.${random.pick(LAST_NAMES)}.${n}@example.org`.toLowerCase();
            case 'phone':
                return `(${random.pick(AREA_CODES)}) 555-01${String(random.int(0, 99)).padStart(2, '0')}`;
            case 'street':
                return `${random.int(100, 9899)} ${random.pick(STREETS)}`;
            case 'city':
                return random.pick(TOWNS);
            case 'state':
                return random.pick(STATES);
            case 'postalCode':
                // ZIP codes below 00501 are not in use.
                return `00${String(random.int(100, 499))}`;
            case 'country':
                return 'United States';
            case 'company':
                return this.unique(key, (attempt) => {
                    const position = (this.used.get(key)?.size ?? 0) + attempt;
                    const base = COMPANIES[position % COMPANIES.length] as string;
                    const round = Math.floor(position / COMPANIES.length);
                    return round === 0 ? base : `${base} ${round + 1}`;
                });
            case 'sentence':
                return random.pick(SENTENCES);
            case 'paragraph':
                return `${random.pick(SENTENCES)} ${random.pick(SENTENCES)} ${random.pick(SENTENCES)}`;
            case 'url':
                return `https://example.org/sample/${n}`;
            case 'ip':
                return `${random.pick(IP_PREFIXES)}.${random.int(1, 254)}`;
            case 'userAgent':
                return random.pick(USER_AGENTS);
            case 'timeZone':
                return random.pick(TIME_ZONES);
            case 'pattern':
                return String(rule['pattern'] ?? '').replace(/\{n\}/g, String(n));
            case 'sequence':
                return this.sequence(object, record);
            case 'const':
                return rule['value'] as Scalar | undefined;
            case 'bool':
                return random.chance(num(rule, 'p', 0.5));
            case 'number': {
                const min = num(rule, 'min', 0);
                const max = num(rule, 'max', 10);
                const factor = 10 ** num(rule, 'scale', 0);
                return Math.round((min + random.next() * (max - min)) * factor) / factor;
            }
            case 'list': {
                const values = strings(rule, 'values') ?? [];
                if (values.length === 0) {
                    return undefined;
                }
                return rule['unique'] === true ? values[record.index % values.length] : random.pick(values);
            }
            case 'pick':
                return field.values === undefined ? undefined : random.weighted(field.values, numbers(rule, 'weights'));
            case 'picks':
                return this.picks(field, rule, random);
            case 'code':
                return this.unique(key, () => {
                    let code = '';
                    for (let index = 0; index < num(rule, 'length', 8); index += 1) {
                        code += CODE_ALPHABET.charAt(random.int(0, CODE_ALPHABET.length - 1));
                    }
                    return code;
                });
            case 'digest':
                return this.digest(key, record.index);
            case 'date':
            case 'datetime':
            case 'time':
            case 'offset':
                return this.timeValue(field, rule, record, random);
            default:
                throw new Error(`The sample-data generator has no rule for kind "${rule.kind}" (${key}).`);
        }
    }

    /** Order within the record's first required parent, or across the object when it has none. */
    private sequence(object: PlanObject, record: GenRecord): number {
        const parentField = object.fields.find((field) => field.type === 'MasterDetail');
        const parent = parentField === undefined ? undefined : record.refs.get(parentField.apiName);
        if (parentField === undefined || parent === undefined) {
            return record.index + 1;
        }
        const siblings = this.recordsOf(object.apiName).filter(
            (other) => other !== record && other.refs.get(parentField.apiName) === parent
        );
        return siblings.length + 1;
    }

    private picks(field: PlanField, rule: PlanRule, random: Random): string | undefined {
        const options = field.values ?? [];
        if (options.length === 0) {
            return undefined;
        }
        const count = random.int(1, Math.min(num(rule, 'max', 2), options.length));
        const chosen = new Set<string>();
        while (chosen.size < count) {
            chosen.add(random.pick(options));
        }
        return options.filter((option) => chosen.has(option)).join(';');
    }

    private timeValue(field: PlanField, rule: PlanRule, record: GenRecord, random: Random): Scalar | undefined {
        if (rule.kind === 'date') {
            const [from, to] = pair(rule, 'days') ?? [-30, 30];
            return this.date(random.int(from, to));
        }
        if (rule.kind === 'datetime') {
            const [from, to] = pair(rule, 'days') ?? [-30, 30];
            const [startHour, endHour] = pair(rule, 'hours') ?? [9, 17];
            return this.dateTime(random.int(from, to), random.int(startHour, endHour), random.pick([0, 30]));
        }
        if (rule.kind === 'time') {
            const [startHour, endHour] = pair(rule, 'hours') ?? [8, 17];
            const minute = random.pick(['00', '30']);
            return `${String(random.int(startHour, endHour)).padStart(2, '0')}:${minute}:00.000Z`;
        }
        const base = record.values.get(String(rule['from'] ?? ''));
        if (typeof base !== 'string') {
            return undefined;
        }
        const unitKey = rule['minutes'] !== undefined ? 'minutes' : rule['hours'] !== undefined ? 'hours' : 'days';
        const unit = unitKey === 'minutes' ? MINUTE_MS : unitKey === 'hours' ? HOUR_MS : DAY_MS;
        const [from, to] = pair(rule, unitKey) ?? [1, 1];
        const shift = random.int(from, to) * unit;
        if (/^\d\d:\d\d:/.test(base)) {
            const minutes = Number(base.slice(0, 2)) * 60 + Number(base.slice(3, 5)) + shift / MINUTE_MS;
            const wrapped = ((minutes % 1440) + 1440) % 1440;
            const hh = String(Math.floor(wrapped / 60)).padStart(2, '0');
            const mm = String(wrapped % 60).padStart(2, '0');
            return `${hh}:${mm}:00.000Z`;
        }
        const baseMs = base.length === 10 ? Date.parse(`${base}T00:00:00.000Z`) : Date.parse(base);
        return field.type === 'Date' ? isoDate(baseMs + shift) : isoDateTime(baseMs + shift);
    }

    private computeDepths(): void {
        const done = new Set<string>();
        for (const record of this.dataset.records) {
            let depth = 0;
            for (const [field, target] of record.refs) {
                const parent = this.dataset.byRef.get(target);
                if (parent === undefined || !done.has(target)) {
                    throw new Error(`${record.ref}.${field} points at ${target}, which is not made before it.`);
                }
                depth = Math.max(depth, parent.depth + 1);
            }
            record.depth = depth;
            done.add(record.ref);
        }
    }
}

/**
 * Generates every record for a run.
 * @param options plan, counts, seed, size, day, and time zone
 */
export function generate(options: GenerateOptions): Dataset {
    return new Generator(options).run();
}
