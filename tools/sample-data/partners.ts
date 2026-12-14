// Corporate partners, their employees, and who leads and belongs to each group (SET-015, A35).
//
// - Every Account with Corporate Partner checked gets 3 to 5 adult employees, taken from people who live
//   alone (not in a family household). Their Account becomes the partner, so their own household of
//   one goes away, and the partner's Partner Contact is one of them.
// - Every Volunteer Group's Leader is an adult, and gets a Group Member row of type Leader. No other
//   member of the group is a Leader, as saveGroup does.
// - A Company Team group whose Account is a partner is led by, and made of, that partner's employees.
//
// A Partner Contact who is also an employee makes a loop (the Account points at the Contact and the
// Contact at the Account), and the loader needs every record's parents made first. So the partner
// Account is loaded first without its Partner Contact, and the loader fills that one field in after
// the people are in: a late link (lateLinksOf).

import type { Dataset, GenRecord, Generator } from './generate.ts';
import { householdOf } from './households.ts';

/** A reference saved by a second update, after both records are in the org. */
export interface LateLink {
    /** The record to update. */
    readonly ref: string;
    readonly type: string;
    readonly field: string;
    /** The record the field points at. */
    readonly target: string;
}

const PARTNER_FLAG = 'PW_Is_Corporate_Partner__c';
const PARTNER_CONTACT = 'PW_Partner_Contact__c';
const COMPANY_TEAM = 'Company Team';
const MIN_EMPLOYEES = 3;
const MAX_EMPLOYEES = 5;
/** The group membership a Group Member record holds. */
const MEMBER_GROUP = 'PW_Volunteer_Group__c';
const MEMBER_CONTACT = 'PW_Contact__c';
const MEMBER_TYPE = 'PW_Member_Type__c';

interface PartnerState {
    /** Plan (not story) Accounts made so far. */
    planAccounts: number;
    /** Partner Account ref to its employees. */
    readonly employees: Map<string, GenRecord[]>;
    /** Group and Contact pairs taken by a Group Member, as `group|contact`. */
    readonly pairs: Set<string>;
}

const states = new WeakMap<Generator, PartnerState>();
const lateLinks = new WeakMap<Dataset, LateLink[]>();

function stateOf(gen: Generator): PartnerState {
    let state = states.get(gen);
    if (state === undefined) {
        state = { planAccounts: 0, employees: new Map(), pairs: new Set() };
        states.set(gen, state);
    }
    return state;
}

/** References the loader saves after every record is in (see the header). */
export function lateLinksOf(dataset: Dataset): readonly LateLink[] {
    return lateLinks.get(dataset) ?? [];
}

function addLateLink(gen: Generator, link: LateLink): void {
    const list = lateLinks.get(gen.dataset) ?? [];
    list.push(link);
    lateLinks.set(gen.dataset, list);
}

/** Takes a record out of the dataset. Only safe when no record points at it and no more of its type are made. */
function drop(gen: Generator, record: GenRecord): void {
    const { dataset } = gen;
    dataset.records.splice(dataset.records.indexOf(record), 1);
    const list = gen.recordsOf(record.type);
    list.splice(list.indexOf(record), 1);
    dataset.byRef.delete(record.ref);
}

/** Moves a record that points at nothing to just before the first record of another type. */
function moveBefore(gen: Generator, record: GenRecord, type: string): void {
    const { records } = gen.dataset;
    records.splice(records.indexOf(record), 1);
    const at = records.findIndex((candidate) => candidate.type === type);
    records.splice(at < 0 ? records.length : at, 0, record);
}

/** Adults who live alone and work for no partner yet, in the order they were made. */
function freeAdults(gen: Generator, taken: ReadonlySet<string>): GenRecord[] {
    return gen
        .recordsOf('Contact')
        .filter(
            (contact) =>
                householdOf(gen, contact)?.role === 'solo' &&
                !gen.isMinor(contact) &&
                gen.ageOf(contact.values.get('Birthdate')) !== undefined &&
                !taken.has(contact.ref)
        );
}

/**
 * Gives each Corporate Partner Account its employees. Runs once, after the last plan Account is made:
 * every Contact exists, nothing points at a household account yet but its own person, and no Account
 * is made after it, so the households of one it takes away leave no gap.
 */
function hireEmployees(gen: Generator): void {
    const state = stateOf(gen);
    const random = gen.random('partners.employees');
    const taken = new Set<string>();
    const partners = gen
        .recordsOf('Account')
        .filter((account) => !account.fromStory && account.values.get(PARTNER_FLAG) === true);
    for (const partner of partners) {
        const pool = freeAdults(gen, taken);
        if (pool.length < MIN_EMPLOYEES) {
            partner.values.set(PARTNER_FLAG, false);
            partner.refs.delete(PARTNER_CONTACT);
            gen.dataset.notes.push(
                `Account ${partner.ref}: not a corporate partner, because fewer than ${MIN_EMPLOYEES} adults live alone.`
            );
            continue;
        }
        const wanted = Math.min(random.int(MIN_EMPLOYEES, MAX_EMPLOYEES), pool.length);
        const staff: GenRecord[] = [];
        while (staff.length < wanted) {
            const [person] = pool.splice(random.int(0, pool.length - 1), 1);
            if (person !== undefined) {
                staff.push(person);
            }
        }
        for (const person of staff) {
            taken.add(person.ref);
            const home = gen.get(person.refs.get('AccountId'));
            person.refs.set('AccountId', partner.ref);
            person.values.set('PW_Manages_Household__c', false);
            if (home !== undefined) {
                drop(gen, home);
            }
        }
        state.employees.set(partner.ref, staff);
        // The partner loads before its people; its Partner Contact follows as a late link.
        partner.refs.delete(PARTNER_CONTACT);
        moveBefore(gen, partner, 'Contact');
        const contact = staff[random.int(0, staff.length - 1)];
        if (contact !== undefined) {
            addLateLink(gen, { ref: partner.ref, type: partner.type, field: PARTNER_CONTACT, target: contact.ref });
        }
    }
}

/** Counts plan Accounts and hires employees after the last one. */
export function shapeAccount(gen: Generator, record: GenRecord): void {
    if (record.fromStory) {
        return;
    }
    const state = stateOf(gen);
    state.planAccounts += 1;
    if (state.planAccounts === (gen.options.counts.get('Account') ?? 0)) {
        hireEmployees(gen);
    }
}

/** The partner's employees when the group is a Company Team of a partner Account, else undefined. */
function teamOf(gen: Generator, group: GenRecord | undefined): GenRecord[] | undefined {
    if (group === undefined || group.values.get('PW_Group_Type__c') !== COMPANY_TEAM) {
        return undefined;
    }
    return stateOf(gen).employees.get(group.refs.get('PW_Account__c') ?? '');
}

function pairKey(group: string, contact: string): string {
    return `${group}|${contact}`;
}

/**
 * Gives a Company Team a partner Account, and gives every group an adult Leader (an employee for a
 * partner's Company Team) and a Leader member row for them. A minor picked as Leader hands it to their
 * guardian.
 */
export function shapeGroup(gen: Generator, group: GenRecord): void {
    const random = gen.random('partners.leader');
    const partners = [...stateOf(gen).employees.keys()];
    if (group.values.get('PW_Group_Type__c') === COMPANY_TEAM && partners.length > 0) {
        // A company team belongs to a company: one of the corporate partners, not someone's household.
        group.refs.set('PW_Account__c', partners[random.int(0, partners.length - 1)] ?? '');
    }
    const team = teamOf(gen, group);
    let leader = gen.get(group.refs.get('PW_Leader__c'));
    if (team !== undefined) {
        leader = team[random.int(0, team.length - 1)];
    } else if (leader !== undefined && gen.isMinor(leader)) {
        leader = gen.get(leader.refs.get('PW_Guardian__c'));
    }
    if (leader === undefined || gen.isMinor(leader)) {
        group.refs.delete('PW_Leader__c');
        return;
    }
    group.refs.set('PW_Leader__c', leader.ref);
    const member = gen.newRecord('PW_Group_Member__c', true);
    member.refs.set(MEMBER_GROUP, group.ref);
    member.refs.set(MEMBER_CONTACT, leader.ref);
    member.values.set(MEMBER_TYPE, 'Leader');
    member.values.set('PW_Joined_On__c', gen.date(-random.int(30, 700)));
    stateOf(gen).pairs.add(pairKey(group.ref, leader.ref));
}

/** A Contact the group may take who is not in it yet, starting at a random place, or undefined. */
function freeMember(gen: Generator, group: GenRecord, start: number): GenRecord | undefined {
    const pairs = stateOf(gen).pairs;
    const pool = teamOf(gen, group) ?? gen.recordsOf('Contact');
    for (let step = 0; step < pool.length; step += 1) {
        const candidate = pool[(start + step) % pool.length];
        if (candidate !== undefined && !pairs.has(pairKey(group.ref, candidate.ref))) {
            return candidate;
        }
    }
    return undefined;
}

/**
 * Keeps a plan Group Member in line: never a second Leader, never a pair taken by a Leader row, and,
 * in a partner's Company Team, only its employees. A member that breaks a rule moves to another
 * person in the group, else to another group.
 */
export function shapeGroupMember(gen: Generator, member: GenRecord): void {
    if (member.fromStory) {
        return;
    }
    const state = stateOf(gen);
    let group = gen.get(member.refs.get(MEMBER_GROUP));
    let contact = gen.get(member.refs.get(MEMBER_CONTACT));
    if (group === undefined || contact === undefined) {
        return;
    }
    const team = teamOf(gen, group);
    const fits = !state.pairs.has(pairKey(group.ref, contact.ref)) && (team === undefined || team.includes(contact));
    if (!fits) {
        const random = gen.random('partners.member');
        const groups = gen.recordsOf('PW_Volunteer_Group__c');
        const first = groups.indexOf(group);
        const start = random.int(0, gen.recordsOf('Contact').length - 1);
        let moved: GenRecord | undefined;
        for (let step = 0; step < groups.length && moved === undefined; step += 1) {
            const candidate = groups[(first + step) % groups.length];
            moved = candidate === undefined ? undefined : freeMember(gen, candidate, start);
            if (moved !== undefined && candidate !== undefined) {
                group = candidate;
            }
        }
        if (moved === undefined) {
            throw new Error(`${member.ref}: every group and person pair is taken.`);
        }
        contact = moved;
        member.refs.set(MEMBER_GROUP, group.ref);
        member.refs.set(MEMBER_CONTACT, contact.ref);
    }
    state.pairs.add(pairKey(group.ref, contact.ref));
    member.values.set(MEMBER_TYPE, gen.isMinor(contact) ? 'Minor' : 'Member');
}
