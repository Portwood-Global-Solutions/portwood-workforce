// Small fixes on top of the plan's rules so the data reads like one believable nonprofit: no two
// people share a name, a household shares a town, the first waiver is a minor's, typed names match
// who accepted, and shift, assignment, and registration statuses agree with whether the date has
// passed. Households, guardians, and who accepts a waiver come from the plan's own rules
// (household, guardian, byAge, copy) in generate.ts and households.ts. Corporate partners' employees,
// group leaders, and who belongs to each group come from partners.ts.

import type { GenRecord, Generator, Scalar } from './generate.ts';
import { householdOf } from './households.ts';
import { shapeAccount, shapeGroup, shapeGroupMember } from './partners.ts';
import { FIRST_NAMES, LAST_NAMES } from './words.ts';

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

function shapeContact(gen: Generator, record: GenRecord): void {
    const household = householdOf(gen, record);
    const manager = household?.manager;
    if (manager !== undefined && manager !== record) {
        // A household lives in one place.
        for (const field of ['MailingCity', 'MailingPostalCode']) {
            const value = manager.values.get(field);
            if (value !== undefined) {
                record.values.set(field, value);
            }
        }
    }
    // No two people share a full name, so the org's duplicate rules have nothing to flag. When every
    // first name is taken with this last name (volume size), the last name gets a second part.
    const familyName = String(record.values.get('LastName') ?? '');
    const names = gen.random('story.firstName');
    let lastName = familyName;
    const wholeName = gen.unique('story.fullName', (attempt) => {
        if (attempt === 0) {
            return `${String(record.values.get('FirstName') ?? '')} ${lastName}`;
        }
        if (attempt >= 60) {
            lastName = `${familyName}-${names.pick(LAST_NAMES)}`.slice(0, 80);
        }
        return `${names.pick(FIRST_NAMES)} ${lastName}`;
    });
    record.values.set('LastName', lastName);
    record.values.set('FirstName', wholeName.slice(0, wholeName.length - lastName.length - 1));
    const first = plainName(record.values.get('FirstName'));
    const last = plainName(lastName);
    record.values.set('Email', `${first}.${last}.${record.index + 1}@example.org`);
    const age = gen.ageOf(record.values.get('Birthdate'));
    if (record.values.has('PW_Age_Range__c') && age !== undefined) {
        record.values.set('PW_Age_Range__c', ageRange(age));
    }
}

function fullName(contact: GenRecord | undefined): string | undefined {
    if (contact === undefined) {
        return undefined;
    }
    return `${String(contact.values.get('FirstName') ?? '')} ${String(contact.values.get('LastName') ?? '')}`.trim();
}

/** The first waiver is always a minor's, so the demo shows a guardian accepting one. */
function pickWaiverContact(gen: Generator, record: GenRecord): void {
    if (record.index !== 0) {
        return;
    }
    const minor = gen.recordsOf('Contact').find((contact) => contact.refs.has('PW_Guardian__c'));
    if (minor !== undefined) {
        record.refs.set('PW_Contact__c', minor.ref);
        record.values.set('PW_Status__c', 'Valid');
    }
}

/** The typed name is the name of whoever accepted: the guardian for a minor, else the person. */
function typeWaiverName(gen: Generator, record: GenRecord): void {
    const byGuardian = record.values.get('PW_Accepted_By__c') === 'Guardian';
    const signer = gen.get(record.refs.get(byGuardian ? 'PW_Guardian__c' : 'PW_Contact__c'));
    const name = fullName(signer);
    if (name !== undefined) {
        record.values.set('PW_Typed_Name__c', name);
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

/** Runs after the per-field rules and before the rules that look at other records. */
export function applyStoryAdjust(gen: Generator, record: GenRecord): void {
    if (record.type === 'PW_Waiver_Acceptance__c') {
        pickWaiverContact(gen, record);
    }
}

/** Runs after every rule has filled one record. */
export function applyStoryAfter(gen: Generator, record: GenRecord): void {
    switch (record.type) {
        case 'Contact':
            shapeContact(gen, record);
            break;
        case 'PW_Waiver_Acceptance__c':
            typeWaiverName(gen, record);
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
        case 'Account':
            shapeAccount(gen, record);
            break;
        case 'PW_Volunteer_Group__c':
            shapeGroup(gen, record);
            break;
        case 'PW_Group_Member__c':
            shapeGroupMember(gen, record);
            break;
        default:
            break;
    }
}
