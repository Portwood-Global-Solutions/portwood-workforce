// Small fixes on top of the plan's per-field rules so the data reads like one believable nonprofit:
// families share a household account, minors have a guardian who signs their waivers, and shift,
// assignment, and registration statuses agree with whether the date has passed.

import type { GenRecord, Generator, Scalar } from './generate.ts';
import { FIRST_NAMES, LAST_NAMES, TOWNS } from './words.ts';

interface Household {
    readonly accountRef: string;
    readonly lastName: string;
    readonly town: string;
    readonly zip: string;
    readonly managerIndex: number;
}

interface Member {
    readonly household: Household;
    readonly role: 'manager' | 'partner' | 'minor';
}

/** Story state for one generator run. */
interface StoryState {
    readonly members: Map<number, Member>;
}

const states = new WeakMap<Generator, StoryState>();

function stateOf(gen: Generator): StoryState {
    let state = states.get(gen);
    if (state === undefined) {
        state = { members: new Map() };
        states.set(gen, state);
    }
    return state;
}

const AGE_RANGES: readonly [number, string][] = [
    [18, 'Under 18'],
    [25, '18 to 24'],
    [35, '25 to 34'],
    [45, '35 to 44'],
    [55, '45 to 54'],
    [65, '55 to 64']
];

function ageRange(age: number): string {
    for (const [below, label] of AGE_RANGES) {
        if (age < below) {
            return label;
        }
    }
    return '65 or older';
}

function plainName(text: Scalar | undefined): string {
    return String(text ?? '')
        .toLowerCase()
        .replace(/[^a-z]/g, '');
}

/** Households take the first contacts: about one person in ten lives in a household of two to four. */
function planHouseholds(gen: Generator): void {
    const contacts = gen.options.counts.get('Contact') ?? 0;
    const state = stateOf(gen);
    const random = gen.random('story.households');
    const wanted = Math.max(1, Math.round(contacts / 10));
    let next = 0;
    for (let household = 0; household < wanted; household += 1) {
        const size = random.int(2, 4);
        if (next + size > contacts) {
            break;
        }
        const lastName = gen.unique('story.householdName', (attempt) =>
            attempt < 20 ? random.pick(LAST_NAMES) : `${random.pick(LAST_NAMES)}-${random.pick(LAST_NAMES)}`
        );
        const account = gen.newRecord('Account', true);
        account.values.set('Name', `${lastName} Household`);
        account.values.set('PW_Is_Household__c', true);
        account.values.set('PW_Is_Corporate_Partner__c', false);
        const info: Household = {
            accountRef: account.ref,
            lastName,
            town: random.pick(TOWNS),
            zip: `00${String(random.int(100, 499))}`,
            managerIndex: next
        };
        state.members.set(next, { household: info, role: 'manager' });
        // The second member is a partner half the time; everyone else in the household is a minor.
        const partner = random.chance(0.5);
        for (let member = 1; member < size; member += 1) {
            const role = member === 1 && partner ? 'partner' : 'minor';
            state.members.set(next + member, { household: info, role });
        }
        next += size;
    }
}

function birthdateForAge(gen: Generator, minAge: number, maxAge: number): string {
    const random = gen.random('story.birthdate');
    const days = random.int(minAge * 365 + 10, maxAge * 365 + 300);
    return gen.date(-days);
}

function shapeContact(gen: Generator, record: GenRecord): void {
    const member = stateOf(gen).members.get(record.index);
    record.refs.delete('PW_Guardian__c');
    record.values.set('PW_Manages_Household__c', false);
    if (member !== undefined) {
        const { household, role } = member;
        record.values.set('LastName', household.lastName);
        record.values.set('MailingCity', household.town);
        record.values.set('MailingPostalCode', household.zip);
        record.refs.set('AccountId', household.accountRef);
        if (role === 'manager') {
            record.values.set('Birthdate', birthdateForAge(gen, 30, 58));
            record.values.set('PW_Manages_Household__c', true);
        } else if (role === 'partner') {
            record.values.set('Birthdate', birthdateForAge(gen, 28, 62));
        } else {
            record.values.set('Birthdate', birthdateForAge(gen, 9, 17));
            record.refs.set('PW_Guardian__c', `ContactRef${household.managerIndex + 1}`);
        }
    } else if ((gen.ageOf(record.values.get('Birthdate')) ?? 99) < 18) {
        // A minor outside a household gets a guardian from the adults made before them.
        const adults = gen
            .recordsOf('Contact')
            .slice(0, record.index)
            .filter((other) => (gen.ageOf(other.values.get('Birthdate')) ?? 0) >= 18);
        if (adults.length > 0) {
            record.refs.set('PW_Guardian__c', gen.random('story.guardian').pick(adults).ref);
        } else {
            record.values.set('Birthdate', birthdateForAge(gen, 18, 70));
        }
    }
    // No two people share a full name, so the org's duplicate rules have nothing to flag.
    const lastName = String(record.values.get('LastName') ?? '');
    const names = gen.random('story.firstName');
    const firstName = gen.unique('story.fullName', (attempt) =>
        attempt === 0
            ? `${String(record.values.get('FirstName') ?? '')} ${lastName}`
            : `${names.pick(FIRST_NAMES)} ${lastName}`
    );
    record.values.set('FirstName', firstName.slice(0, firstName.length - lastName.length - 1));
    const first = plainName(record.values.get('FirstName'));
    const last = plainName(lastName);
    record.values.set('Email', `${first}.${last}.${record.index + 1}@example.org`);
    const age = gen.ageOf(record.values.get('Birthdate'));
    if (record.values.has('PW_Age_Range__c') && age !== undefined) {
        record.values.set('PW_Age_Range__c', ageRange(age));
    }
}

function isMinor(gen: Generator, contact: GenRecord | undefined): boolean {
    return contact !== undefined && (gen.ageOf(contact.values.get('Birthdate')) ?? 99) < 18;
}

function fullName(contact: GenRecord | undefined): string | undefined {
    if (contact === undefined) {
        return undefined;
    }
    return `${String(contact.values.get('FirstName') ?? '')} ${String(contact.values.get('LastName') ?? '')}`.trim();
}

function shapeWaiver(gen: Generator, record: GenRecord): void {
    if (record.index === 0) {
        // The first waiver is always a minor's, signed by their guardian.
        const minor = gen.recordsOf('Contact').find((contact) => contact.refs.has('PW_Guardian__c'));
        if (minor !== undefined) {
            record.refs.set('PW_Contact__c', minor.ref);
            record.values.set('PW_Status__c', 'Valid');
        }
    }
    const contact = gen.get(record.refs.get('PW_Contact__c'));
    const guardianRef = contact?.refs.get('PW_Guardian__c');
    if (isMinor(gen, contact) && guardianRef !== undefined) {
        record.values.set('PW_Accepted_By__c', 'Guardian');
        record.refs.set('PW_Guardian__c', guardianRef);
        const name = fullName(gen.get(guardianRef));
        if (name !== undefined) {
            record.values.set('PW_Typed_Name__c', name);
        }
        return;
    }
    record.values.set('PW_Accepted_By__c', 'Self');
    record.refs.delete('PW_Guardian__c');
    const name = fullName(contact);
    if (name !== undefined) {
        record.values.set('PW_Typed_Name__c', name);
    }
}

function shapeGroupMember(gen: Generator, record: GenRecord): void {
    const minor = isMinor(gen, gen.get(record.refs.get('PW_Contact__c')));
    if (minor) {
        record.values.set('PW_Member_Type__c', 'Minor');
    } else if (record.values.get('PW_Member_Type__c') === 'Minor') {
        record.values.set('PW_Member_Type__c', 'Member');
    }
}

function isPast(gen: Generator, value: Scalar | undefined): boolean {
    return typeof value === 'string' && Date.parse(value) < gen.nowMs;
}

function shapeShift(gen: Generator, record: GenRecord): void {
    const status = record.values.get('PW_Status__c');
    const past = isPast(gen, record.values.get('PW_Start__c'));
    if (past && (status === 'Open' || status === 'Full')) {
        record.values.set('PW_Status__c', 'Completed');
    } else if (!past && status === 'Completed') {
        record.values.set('PW_Status__c', 'Open');
    }
}

const HOURS_FIELDS = ['PW_Hours__c', 'PW_Hours_Status__c', 'PW_Staff_Rating__c'];

function shapeAssignment(gen: Generator, record: GenRecord): void {
    const shift = gen.get(record.refs.get('PW_Shift__c'));
    const status = record.values.get('PW_Status__c');
    const past = isPast(gen, shift?.values.get('PW_Start__c'));
    let next = status;
    if (shift?.values.get('PW_Status__c') === 'Cancelled') {
        next = 'Cancelled';
    } else if (past && (status === 'Requested' || status === 'Confirmed' || status === 'Waitlisted')) {
        next = 'Completed';
    } else if (!past && (status === 'Completed' || status === 'No Show' || status === 'Checked In')) {
        next = 'Confirmed';
    }
    if (next !== undefined) {
        record.values.set('PW_Status__c', next);
    }
    if (next === 'Completed') {
        if (!record.values.has('PW_Hours__c')) {
            record.values.set('PW_Hours__c', gen.random('story.hours').int(2, 4));
        }
        if (!record.values.has('PW_Hours_Status__c')) {
            record.values.set('PW_Hours_Status__c', 'Approved');
        }
    } else {
        for (const field of HOURS_FIELDS) {
            record.values.delete(field);
        }
        record.userFields.delete('PW_Hours_Approved_By__c');
    }
}

function shapeRegistration(gen: Generator, record: GenRecord): void {
    const event = gen.get(record.refs.get('PW_Event__c'));
    const status = record.values.get('PW_Status__c');
    const past = isPast(gen, event?.values.get('PW_Start__c'));
    if (event?.values.get('PW_Status__c') === 'Cancelled') {
        record.values.set('PW_Status__c', 'Cancelled');
    } else if (past && (status === 'Registered' || status === 'Waitlisted')) {
        record.values.set('PW_Status__c', 'Attended');
    } else if (!past && (status === 'Attended' || status === 'No Show')) {
        record.values.set('PW_Status__c', 'Registered');
    }
}

function shapeApplication(record: GenRecord): void {
    if (record.values.get('PW_Status__c') === 'Submitted') {
        record.values.delete('PW_Reviewed_On__c');
        record.values.delete('PW_Decision_Note__c');
        record.userFields.delete('PW_Reviewer__c');
    }
}

/** Runs before the plan makes the records of an object. */
export function applyStoryBefore(gen: Generator, type: string): void {
    if (type === 'Contact') {
        planHouseholds(gen);
    }
}

/** Runs after the plan fills one record. */
export function applyStoryAfter(gen: Generator, record: GenRecord): void {
    switch (record.type) {
        case 'Contact':
            shapeContact(gen, record);
            break;
        case 'Account':
            record.values.set('PW_Is_Household__c', false);
            break;
        case 'PW_Waiver_Acceptance__c':
            shapeWaiver(gen, record);
            break;
        case 'PW_Group_Member__c':
            shapeGroupMember(gen, record);
            break;
        case 'PW_Shift__c':
            shapeShift(gen, record);
            break;
        case 'PW_Assignment__c':
            shapeAssignment(gen, record);
            break;
        case 'PW_Registration__c':
            shapeRegistration(gen, record);
            break;
        case 'PW_Application__c':
            shapeApplication(record);
            break;
        default:
            break;
    }
}
