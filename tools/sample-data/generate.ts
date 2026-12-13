// Turns the sample-data plan into records. Deterministic: the same plan, seed, size, day, and time
// zone always give the same records. References between records are kept as reference Ids
// (`ContactRef12`) until load time, when the loader swaps in the real record Ids.
//
// Each record goes through these steps: parent rules (then the object's unique pair, if it has one),
// the other per-field rules, offsets (which read other fields of the same record), the story's
// adjustments, the rules that look at other records (household, guardian, byAge, copy), and the
// story's finishing touches. Fields the plan marks writable: false are never written.

import { createHash } from 'node:crypto';
import type { Plan, PlanField, PlanObject, PlanRule } from './plan.ts';
import { Streams } from './random.ts';
import type { Random } from './random.ts';
import type { Size } from './sizes.ts';
import { householdOf, joinHousehold, planHouseholds } from './households.ts';
import { applyStoryAdjust, applyStoryAfter } from './story.ts';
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
    /** Things the run changed from what was asked (a count capped by a unique pair, say). */
    readonly notes: string[];
}

/**
 * Every sample digest starts with these hex digits, so the tool can find records of objects with no
 * sample key (portal sessions, login challenges, rate limit buckets) without its manifest. A real
 * SHA-256 digest starts with them about once in 2^64 values.
 */
export const SAMPLE_DIGEST_MARK = '5a3b1eda7a5eed00';

/** Rules that read other records or the record's age; they run after the story's adjustments. */
const RELATIONAL_KINDS = new Set(['household', 'guardian', 'byAge', 'copy']);
/** Order the relational rules run in: a minor's guardian needs the household, byAge needs the guardian. */
const RELATIONAL_ORDER = ['household', 'guardian', 'byAge', 'copy'];

/** Who counts as a minor on an object with a guardian rule. */
export interface AgeRule {
    readonly birthdate: string;
    readonly minorBelow: number;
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
    /** The sample key field per object, for objects that have one. */
    private readonly keyFields = new Map<string, string>();
    private readonly keyPrefixes = new Map<string, string>();
    /** The guardian rule's birthdate field and minor age, per object. */
    private readonly ageRules = new Map<string, AgeRule>();
    /** Objects whose household accounts carry a flag: the flag field, false on every other record. */
    private readonly householdFlags = new Map<string, string>();
    private readonly objects = new Map<string, PlanObject>();

    constructor(options: GenerateOptions) {
        this.options = options;
        this.streams = new Streams(options.seed);
        for (const object of options.plan.objects) {
            this.objects.set(object.apiName, object);
            for (const field of object.fields) {
                if (field.rule.kind === 'sampleKey') {
                    this.keyFields.set(object.apiName, field.apiName);
                }
                if (field.rule.kind === 'guardian') {
                    this.ageRules.set(object.apiName, {
                        birthdate: String(field.rule['birthdate'] ?? 'Birthdate'),
                        minorBelow: num(field.rule, 'minorBelow', 18)
                    });
                }
                const flag = field.rule['accountFlag'];
                if (field.rule.kind === 'household' && field.referenceTo !== undefined && typeof flag === 'string') {
                    this.householdFlags.set(field.referenceTo, flag);
                }
            }
        }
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
            types: options.plan.objects.map((object) => object.apiName),
            notes: []
        };
    }

    objectOf(type: string): PlanObject | undefined {
        return this.objects.get(type);
    }

    /** The guardian rule's birthdate field and minor age for an object, if it has one. */
    ageRuleOf(type: string): AgeRule | undefined {
        return this.ageRules.get(type);
    }

    /** True when the record is younger than its object's minor age (by the guardian rule's birthdate). */
    isMinor(record: GenRecord | undefined): boolean {
        if (record === undefined) {
            return false;
        }
        const rule = this.ageRules.get(record.type) ?? { birthdate: 'Birthdate', minorBelow: 18 };
        const age = this.ageOf(record.values.get(rule.birthdate));
        return age !== undefined && age < rule.minorBelow;
    }

    /**
     * The tool's own key for a record: `sd-`, 12 hex digits from the seed and object, and the record's
     * number. Unique within an object, the same for the same seed, and different for another seed.
     */
    seedRef(type: string, index: number): string {
        let prefix = this.keyPrefixes.get(type);
        if (prefix === undefined) {
            prefix = createHash('sha256').update(`${this.options.seed}|${type}`).digest('hex').slice(0, 12);
            this.keyPrefixes.set(type, prefix);
        }
        return `sd-${prefix}-${index + 1}`;
    }

    /** A birthdate that makes someone between minAge and maxAge years old today. */
    birthdateForAge(minAge: number, maxAge: number): string {
        const random = this.random('rules.birthdate');
        const days = random.int(minAge * 365 + 10, maxAge * 365 + 300);
        return this.date(-days);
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
        const keyField = this.keyFields.get(type);
        if (keyField !== undefined) {
            record.values.set(keyField, this.seedRef(type, record.index));
        }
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

    /** A 64-hex-digit digest that starts with SAMPLE_DIGEST_MARK. */
    digest(key: string, index: number): string {
        const hash = createHash('sha256').update(`${this.options.seed}|${key}|${index}`).digest('hex');
        return `${SAMPLE_DIGEST_MARK}${hash}`.slice(0, 64);
    }

    run(): Dataset {
        for (const object of this.options.plan.objects) {
            const count = this.prepare(object, this.options.counts.get(object.apiName) ?? 0);
            for (let index = 0; index < count; index += 1) {
                const record = this.newRecord(object.apiName);
                this.fill(object, record);
                applyStoryAdjust(this, record);
                this.relate(object, record);
                applyStoryAfter(this, record);
            }
        }
        this.scrub();
        this.computeDepths();
        return this.dataset;
    }

    /** Plans households and caps a unique pair's count. Returns how many records to make. */
    private prepare(object: PlanObject, count: number): number {
        for (const field of object.fields) {
            if (field.rule.kind === 'household') {
                planHouseholds(this, object, field, count);
            }
        }
        if (object.unique.length === 0 || count === 0) {
            return count;
        }
        const combinations = this.pairLists(object).reduce((product, list) => product * list.length, 1);
        if (combinations < count) {
            this.dataset.notes.push(
                `${object.apiName}: ${count} asked, ${combinations} made (${object.unique.join(' and ')} pairs never repeat).`
            );
            return combinations;
        }
        return count;
    }

    private fill(object: PlanObject, record: GenRecord): void {
        const rule = object.name.rule;
        if (object.name.type === 'Text' && rule !== undefined) {
            const value = this.nameValue(object, rule, record);
            if (value !== undefined) {
                record.values.set('Name', value);
            }
        }
        const parents = object.fields.filter((field) => field.rule.kind === 'parent');
        const offsets = object.fields.filter((field) => field.rule.kind === 'offset');
        const others = object.fields.filter(
            (field) =>
                field.rule.kind !== 'parent' && field.rule.kind !== 'offset' && !RELATIONAL_KINDS.has(field.rule.kind)
        );
        for (const field of parents) {
            this.fillField(object, field, record);
        }
        this.pairUp(object, record);
        for (const field of [...others, ...offsets]) {
            this.fillField(object, field, record);
        }
    }

    /** Runs the rules that look at other records, in RELATIONAL_ORDER. */
    private relate(object: PlanObject, record: GenRecord): void {
        for (const kind of RELATIONAL_ORDER) {
            for (const field of object.fields) {
                if (field.rule.kind === kind && field.writable) {
                    this.applyRule(object, field, field.rule, record, `${object.apiName}.${field.apiName}`);
                }
            }
        }
        const flag = this.householdFlags.get(object.apiName);
        if (flag !== undefined && !record.fromStory) {
            // Household accounts are made by the household rule; every other account is not one.
            record.values.set(flag, false);
        }
    }

    /** The records each field of the object's unique pair can point at. */
    private pairLists(object: PlanObject): GenRecord[][] {
        return object.unique.map((name) => {
            const field = object.fields.find((candidate) => candidate.apiName === name);
            return this.dataset.byType.get(field?.referenceTo ?? '') ?? [];
        });
    }

    /**
     * Keeps a join object's pair from repeating: when the parents the rules picked are taken, moves to
     * the next free pair, changing the last field first (so a spread first field stays spread).
     */
    private pairUp(object: PlanObject, record: GenRecord): void {
        if (object.unique.length === 0) {
            return;
        }
        const lists = this.pairLists(object);
        if (lists.some((list) => list.length === 0)) {
            return;
        }
        const start = object.unique.map((name) => this.get(record.refs.get(name))?.index ?? 0);
        const total = lists.reduce((product, list) => product * list.length, 1);
        let used = this.used.get(`pair:${object.apiName}`);
        if (used === undefined) {
            used = new Set();
            this.used.set(`pair:${object.apiName}`, used);
        }
        for (let step = 0; step < total; step += 1) {
            const tuple = [...start];
            let carry = step;
            for (let position = tuple.length - 1; position >= 0 && carry > 0; position -= 1) {
                const size = lists[position]?.length ?? 1;
                const sum = (tuple[position] ?? 0) + carry;
                tuple[position] = sum % size;
                carry = Math.floor(sum / size);
            }
            const refs = tuple.map((at, position) => lists[position]?.[at]?.ref ?? '');
            const key = refs.join('|');
            if (!used.has(key)) {
                used.add(key);
                object.unique.forEach((name, position) => record.refs.set(name, refs[position] ?? ''));
                return;
            }
        }
        throw new Error(`${object.apiName}: no ${object.unique.join(' and ')} pair is left for ${record.ref}.`);
    }

    /** Removes every value of a field the plan marks writable: false, whoever set it. */
    private scrub(): void {
        for (const object of this.options.plan.objects) {
            const locked = object.fields.filter((field) => !field.writable).map((field) => field.apiName);
            if (locked.length === 0) {
                continue;
            }
            for (const record of this.dataset.byType.get(object.apiName) ?? []) {
                for (const name of locked) {
                    record.values.delete(name);
                    record.refs.delete(name);
                    record.userFields.delete(name);
                }
            }
        }
    }

    /** Sets a field again from its own rule (used when a household name must change). */
    refill(object: PlanObject, fieldName: string, record: GenRecord): void {
        const field = object.fields.find((candidate) => candidate.apiName === fieldName);
        if (field !== undefined) {
            this.clear(record, fieldName);
            this.applyRule(object, field, field.rule, record, `${object.apiName}.${field.apiName}.again`);
        }
    }

    private clear(record: GenRecord, fieldName: string): void {
        record.values.delete(fieldName);
        record.refs.delete(fieldName);
        record.userFields.delete(fieldName);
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
        const nameField: PlanField = { apiName: 'Name', type: 'Text', required: true, writable: true, rule };
        const value = this.value(object, nameField, rule, record, `${object.apiName}.Name`);
        return typeof value === 'string' ? value : undefined;
    }

    private fillField(object: PlanObject, field: PlanField, record: GenRecord): void {
        if (!field.writable) {
            return;
        }
        const covered = this.coverage(field, record.index);
        if (covered !== undefined) {
            record.values.set(field.apiName, covered);
            return;
        }
        this.applyRule(object, field, field.rule, record, `${object.apiName}.${field.apiName}`);
    }

    /**
     * Sets one field by one rule: the field's own rule, or a rule nested in byAge. `key` names the
     * random stream, so a nested rule never shifts the field's own stream.
     */
    private applyRule(object: PlanObject, field: PlanField, rule: PlanRule, record: GenRecord, key: string): void {
        if (!field.writable) {
            return;
        }
        const random = this.random(key);
        const blank = num(rule, 'blank', 0);
        if (blank > 0 && random.chance(blank)) {
            return;
        }
        switch (rule.kind) {
            case 'blank':
            case 'derived':
                return;
            case 'currentUser':
                record.userFields.add(field.apiName);
                return;
            case 'sampleKey':
                record.values.set(field.apiName, this.seedRef(object.apiName, record.index));
                return;
            case 'parent': {
                const target = this.chooseParent(field, rule, record, random);
                if (target !== undefined) {
                    record.refs.set(field.apiName, target);
                }
                return;
            }
            case 'geo': {
                const base = field.apiName.replace(/__c$/, '');
                record.values.set(`${base}__Latitude__s`, Math.round((41.8 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6);
                record.values.set(
                    `${base}__Longitude__s`,
                    Math.round((-87.7 + (random.next() - 0.5) * 0.4) * 1e6) / 1e6
                );
                return;
            }
            case 'household':
                joinHousehold(this, object, field, record);
                return;
            case 'guardian':
                this.guardian(object, field, rule, record, random);
                return;
            case 'byAge':
                this.byAge(object, field, rule, record, key);
                return;
            case 'copy':
                this.copy(field, rule, record);
                return;
            default:
                break;
        }
        const make = (attempt: number): string => {
            const value = this.value(object, field, rule, record, key);
            const text = value === undefined ? '' : String(this.coerce(field, value));
            return attempt < 10 ? text : this.withSuffix(field, text, attempt);
        };
        const value = this.value(object, field, rule, record, key);
        if (value === undefined) {
            return;
        }
        const coerced = this.coerce(field, value);
        if (field.unique === true && typeof coerced === 'string') {
            // A unique field never repeats: try the rule again, then add a number.
            record.values.set(
                field.apiName,
                this.unique(`unique:${key}`, (attempt) => (attempt === 0 ? coerced : make(attempt)))
            );
            return;
        }
        record.values.set(field.apiName, coerced);
    }

    private withSuffix(field: PlanField, text: string, attempt: number): string {
        const suffix = `-${attempt}`;
        const room = (field.length ?? 255) - suffix.length;
        return `${text.slice(0, Math.max(0, room))}${suffix}`;
    }

    /**
     * guardian: a minor (younger than minorBelow by the birthdate field) gets the adult who manages
     * their household, else an adult made earlier. Everyone else has none. A minor made before any
     * adult becomes an adult, so no minor is left without a guardian.
     */
    private guardian(object: PlanObject, field: PlanField, rule: PlanRule, record: GenRecord, random: Random): void {
        const birthdate = String(rule['birthdate'] ?? 'Birthdate');
        const minorBelow = num(rule, 'minorBelow', 18);
        const isAdult = (other: GenRecord): boolean => (this.ageOf(other.values.get(birthdate)) ?? 0) >= minorBelow;
        this.clear(record, field.apiName);
        if (!this.isMinor(record)) {
            return;
        }
        const manager = householdOf(this, record)?.manager;
        if (manager !== undefined && manager !== record && isAdult(manager)) {
            record.refs.set(field.apiName, manager.ref);
            return;
        }
        const adults = this.recordsOf(object.apiName).slice(0, record.index).filter(isAdult);
        if (adults.length > 0) {
            record.refs.set(field.apiName, random.pick(adults).ref);
            return;
        }
        record.values.set(birthdate, this.birthdateForAge(minorBelow, 70));
    }

    /** byAge: the minor rule when the Contact in the `contact` field is a minor, else the adult rule. */
    private byAge(object: PlanObject, field: PlanField, rule: PlanRule, record: GenRecord, key: string): void {
        const contact = this.get(record.refs.get(String(rule['contact'] ?? '')));
        const minorBelow = num(rule, 'minorBelow', 18);
        const ageRule = contact === undefined ? undefined : this.ageRules.get(contact.type);
        const age = contact?.values.get(ageRule?.birthdate ?? 'Birthdate');
        const minor = (this.ageOf(age) ?? minorBelow) < minorBelow;
        const branch = rule[minor ? 'minor' : 'adult'];
        this.clear(record, field.apiName);
        if (typeof branch === 'object' && branch !== null && typeof (branch as PlanRule).kind === 'string') {
            this.applyRule(object, field, branch as PlanRule, record, `${key}.${minor ? 'minor' : 'adult'}`);
        }
    }

    /** copy: the value of `field` on the record the `from` lookup points at. */
    private copy(field: PlanField, rule: PlanRule, record: GenRecord): void {
        const source = this.get(record.refs.get(String(rule['from'] ?? '')));
        const name = String(rule['field'] ?? '');
        this.clear(record, field.apiName);
        const ref = source?.refs.get(name);
        const value = source?.values.get(name);
        if (ref !== undefined) {
            record.refs.set(field.apiName, ref);
        } else if (value !== undefined) {
            record.values.set(field.apiName, this.coerce(field, value));
        } else if (source?.userFields.has(name) === true) {
            record.userFields.add(field.apiName);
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

    private value(
        object: PlanObject,
        field: PlanField,
        rule: PlanRule,
        record: GenRecord,
        key: string
    ): Scalar | undefined {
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
            case 'pick': {
                // A rule may list its own values (a byAge branch picks from part of the picklist).
                const values = strings(rule, 'values') ?? field.values;
                return values === undefined || values.length === 0
                    ? undefined
                    : random.weighted(values, numbers(rule, 'weights'));
            }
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
