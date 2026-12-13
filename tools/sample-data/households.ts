// The household rule: about `share` of the people live in household accounts of `size` people. The
// accounts are made before the people (so a person can point at theirs), named from the first
// member's fields by `accountName` ("{LastName} Household"), and carry `accountFlag`. The first member
// manages the household (`managerFlag`); the second is a partner half the time; everyone else is a
// minor. When the object has a guardian rule, members get birthdates that fit their role, so every
// minor in a household has the manager as guardian. With `solo: true`, everyone else gets a household
// account of their own (role `solo`): they manage it, and their birthdate is left as their own rule
// made it. This matches Portwood, which gives every volunteer with no Account a household (A15).

import type { GenRecord, Generator } from './generate.ts';
import type { PlanField, PlanObject } from './plan.ts';

export type HouseholdRole = 'manager' | 'partner' | 'minor' | 'solo';

interface Household {
    readonly accountRef: string;
    readonly accountType: string;
    readonly managerIndex: number;
}

interface Membership {
    readonly household: Household;
    readonly role: HouseholdRole;
}

export interface HouseholdInfo {
    readonly role: HouseholdRole;
    readonly accountRef: string;
    /** The household's first member, who manages it (undefined until made). */
    readonly manager: GenRecord | undefined;
}

/** Members by object, then by record index. */
const members = new WeakMap<Generator, Map<string, Map<number, Membership>>>();

function membersOf(gen: Generator, type: string): Map<number, Membership> {
    let byType = members.get(gen);
    if (byType === undefined) {
        byType = new Map();
        members.set(gen, byType);
    }
    let byIndex = byType.get(type);
    if (byIndex === undefined) {
        byIndex = new Map();
        byType.set(type, byIndex);
    }
    return byIndex;
}

function sizeRange(field: PlanField): readonly [number, number] {
    const size = field.rule['size'];
    if (Array.isArray(size) && typeof size[0] === 'number') {
        const low = Math.max(1, size[0]);
        return [low, Math.max(low, typeof size[1] === 'number' ? size[1] : low)];
    }
    return [2, 4];
}

/** The `{Field}` names in an account name template. */
function placeholders(template: string): string[] {
    return [...template.matchAll(/\{(\w+)\}/g)].map((match) => match[1] ?? '');
}

function render(template: string, record: GenRecord): string {
    return template.replace(/\{(\w+)\}/g, (_match, name: string) => String(record.values.get(name) ?? '')).trim();
}

/**
 * Plans the households for an object's records before any is made: which record indexes live
 * together, and one account per household.
 * @param gen the generator
 * @param object the object with the household rule (Contact)
 * @param field the household lookup (AccountId)
 * @param count how many records of the object this run makes
 */
export function planHouseholds(gen: Generator, object: PlanObject, field: PlanField, count: number): void {
    const accountType = field.referenceTo;
    if (accountType === undefined) {
        return;
    }
    const share = typeof field.rule['share'] === 'number' ? field.rule['share'] : 0;
    const people = Math.round(count * share);
    const [low, high] = sizeRange(field);
    const random = gen.random(`${object.apiName}.${field.apiName}.households`);
    const flag = field.rule['accountFlag'];
    const byIndex = membersOf(gen, object.apiName);
    let next = 0;
    while (next < people) {
        const size = random.int(low, high);
        if (next + size > count) {
            break;
        }
        const account = gen.newRecord(accountType, true);
        if (typeof flag === 'string') {
            account.values.set(flag, true);
        }
        const household: Household = { accountRef: account.ref, accountType, managerIndex: next };
        const partner = random.chance(0.5);
        for (let member = 0; member < size; member += 1) {
            const role: HouseholdRole = member === 0 ? 'manager' : member === 1 && partner ? 'partner' : 'minor';
            byIndex.set(next + member, { household, role });
        }
        next += size;
    }
    if (field.rule['solo'] !== true) {
        return;
    }
    for (let index = 0; index < count; index += 1) {
        if (!byIndex.has(index)) {
            const account = gen.newRecord(accountType, true);
            if (typeof flag === 'string') {
                account.values.set(flag, true);
            }
            byIndex.set(index, {
                household: { accountRef: account.ref, accountType, managerIndex: index },
                role: 'solo'
            });
        }
    }
}

/** The household a record lives in, if any. */
export function householdOf(gen: Generator, record: GenRecord): HouseholdInfo | undefined {
    const membership = membersOf(gen, record.type).get(record.index);
    if (membership === undefined) {
        return undefined;
    }
    return {
        role: membership.role,
        accountRef: membership.household.accountRef,
        manager: gen.recordsOf(record.type)[membership.household.managerIndex]
    };
}

/** Birthdates that fit each role, when the object has a guardian rule. */
function shapeAge(gen: Generator, record: GenRecord, role: HouseholdRole): void {
    const ages = gen.ageRuleOf(record.type);
    if (ages === undefined) {
        return;
    }
    const adult = Math.max(ages.minorBelow, 18);
    const birthdate =
        role === 'manager'
            ? gen.birthdateForAge(adult + 12, adult + 40)
            : role === 'partner'
              ? gen.birthdateForAge(adult + 10, adult + 44)
              : gen.birthdateForAge(Math.max(1, ages.minorBelow - 9), ages.minorBelow - 1);
    record.values.set(ages.birthdate, birthdate);
}

/**
 * Applies the household rule to one record: points it at its household account (or leaves the lookup
 * empty), sets the manager flag, and, for the manager, names the account. Other members take the
 * manager's values for the fields the name uses, so the Rivera Household is full of Riveras.
 * @param gen the generator
 * @param object the object with the household rule
 * @param field the household lookup
 * @param record the record being made
 */
export function joinHousehold(gen: Generator, object: PlanObject, field: PlanField, record: GenRecord): void {
    const managerFlag = field.rule['managerFlag'];
    const template = String(field.rule['accountName'] ?? '{LastName} Household');
    const membership = membersOf(gen, object.apiName).get(record.index);
    record.refs.delete(field.apiName);
    if (typeof managerFlag === 'string') {
        record.values.set(managerFlag, membership?.role === 'manager' || membership?.role === 'solo');
    }
    if (membership === undefined) {
        return;
    }
    const { household, role } = membership;
    record.refs.set(field.apiName, household.accountRef);
    if (role !== 'solo') {
        shapeAge(gen, record, role);
    }
    const names = placeholders(template);
    if (role !== 'manager' && role !== 'solo') {
        const manager = gen.recordsOf(object.apiName)[household.managerIndex];
        for (const name of names) {
            const value = manager?.values.get(name);
            if (value !== undefined) {
                record.values.set(name, value);
            }
        }
        return;
    }
    if (role === 'solo') {
        // A household of one takes its person's name as it is: two Lee Households are fine, and
        // renaming people to keep these names unique would bend every last name in the data.
        gen.get(household.accountRef)?.values.set('Name', render(template, record));
        return;
    }
    // No two family households share a name: pick the manager's name fields again until the name is new;
    // after 20 tries, join two picks ("Rivera-Chen"), as families often do.
    const first = new Map(names.map((name) => [name, record.values.get(name)]));
    const accountName = gen.unique(`household:${household.accountType}`, (attempt) => {
        if (attempt > 0) {
            names.forEach((name) => gen.refill(object, name, record));
        }
        if (attempt >= 20) {
            for (const name of names) {
                const length = object.fields.find((field) => field.apiName === name)?.length ?? 80;
                const joined = `${String(first.get(name) ?? '')}-${String(record.values.get(name) ?? '')}`;
                record.values.set(name, joined.slice(0, length));
            }
        }
        return render(template, record);
    });
    gen.get(household.accountRef)?.values.set('Name', accountName);
}
