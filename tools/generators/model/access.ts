// Works out object and field access for each permission set from the score's access blocks and field flags.
import type { AccessLetter, FieldAccessLevel, FieldDef, ObjectDef, PermissionSetDef } from './model.ts';
import { isComputed } from './model.ts';

/**
 * Standard fields that permission sets cannot grant, because field-level security does not apply to them:
 * they are visible to anyone who can read the record. Name (and Contact's FirstName and LastName, the
 * parts of its Name) and OwnerId are always visible. AccountId is not on this list (A24): orgs control
 * Contact.AccountId with field-level security, so the model grants it like any other field.
 */
const ALWAYS_VISIBLE_STANDARD = new Set<string>(['Name', 'FirstName', 'LastName', 'OwnerId']);

/** Address parts are granted through their compound address field. */
const COMPOUND_FIELD = new Map<string, string>([
    ['MailingStreet', 'MailingAddress'],
    ['MailingCity', 'MailingAddress'],
    ['MailingState', 'MailingAddress'],
    ['MailingPostalCode', 'MailingAddress'],
    ['MailingCountry', 'MailingAddress'],
    ['BillingStreet', 'BillingAddress'],
    ['BillingCity', 'BillingAddress'],
    ['BillingState', 'BillingAddress'],
    ['BillingPostalCode', 'BillingAddress'],
    ['BillingCountry', 'BillingAddress']
]);

const NO_LETTERS: ReadonlySet<AccessLetter> = new Set<AccessLetter>();

/** The object letters a permission set holds on an object. The guest set never holds any. */
export function objectLetters(object: ObjectDef, permissionSet: PermissionSetDef): ReadonlySet<AccessLetter> {
    if (permissionSet.noDataAccess) {
        return NO_LETTERS;
    }
    return object.access.get(permissionSet.alias) ?? NO_LETTERS;
}

/** The field name a permission set grants for this field, or undefined when it cannot be granted. */
export function permissionFieldName(object: ObjectDef, field: FieldDef): string | undefined {
    if (object.kind !== 'object' && object.kind !== 'standard') {
        return undefined;
    }
    if (field.required || field.type === 'MasterDetail') {
        return undefined;
    }
    if (field.standard && ALWAYS_VISIBLE_STANDARD.has(field.apiName)) {
        return undefined;
    }
    return `${object.apiName}.${COMPOUND_FIELD.get(field.apiName) ?? field.apiName}`;
}

function cap(level: FieldAccessLevel, max: FieldAccessLevel): FieldAccessLevel {
    const rank: Record<FieldAccessLevel, number> = { none: 0, read: 1, edit: 2 };
    return rank[level] <= rank[max] ? level : max;
}

/** The access a permission set gets on one field. */
export function fieldLevel(object: ObjectDef, field: FieldDef, permissionSet: PermissionSetDef): FieldAccessLevel {
    const letters = objectLetters(object, permissionSet);
    if (!letters.has('R') || field.apexOnly || permissionSet.recordsOnly) {
        return 'none';
    }
    const objectMax: FieldAccessLevel =
        letters.has('E') && !isComputed(field) && !field.systemManaged ? 'edit' : 'read';
    if (permissionSet.fieldGroups.length > 0 || field.group !== undefined) {
        const inGroup = field.group !== undefined && permissionSet.fieldGroups.includes(field.group);
        return inGroup ? objectMax : 'none';
    }
    const explicit = field.access.get(permissionSet.alias) ?? field.access.get('*');
    if (explicit !== undefined) {
        return cap(explicit, objectMax);
    }
    if (permissionSet.alias === 'portal' && field.staffOnly) {
        return 'none';
    }
    if (permissionSet.alias === 'portal' && field.staffOnlyEdit) {
        return cap(objectMax, 'read');
    }
    return objectMax;
}
