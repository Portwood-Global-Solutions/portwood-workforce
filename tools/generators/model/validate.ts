// Checks the score before anything is written, so mistakes fail here in plain words instead of in a deploy.
import type { FieldDef, Model, ObjectDef, PermissionSetDef } from './model.ts';
import { allFields, isComputed, isDataObject, masterDetailFields } from './model.ts';

/**
 * Words Code Analyzer's ProtectSensitiveData rule looks for inside field API names (substring, any case).
 * The union of both word lists in the installed rule, so a name that passes here passes there.
 */
export const SECRET_WORDS: readonly string[] = [
    'ACCESS',
    'AES128',
    'AES192',
    'AES256',
    'AUTH',
    'BASIC',
    'BEARER',
    'CERT',
    'CODE',
    'COOKIE',
    'CRED',
    'ENCRYPT',
    'FALSE',
    'GRANT_TYPE',
    'HASH',
    'HMAC',
    'JWT',
    'KEY',
    'LOGIN',
    'PASS',
    'PRIVATE',
    'PUBLIC',
    'REFRESH',
    'SALT',
    'SECRET',
    'SESSIONID',
    'SESSION_ID',
    'SIGN',
    'TOKEN',
    'TRUE'
];

/** Privacy words the same rule flags on any object unless the field is encrypted. */
export const PRIVACY_WORDS: readonly string[] = [
    'SSN',
    'SOCIALSECURITY',
    'SOCIAL_SECURITY',
    'NATIONALID',
    'NATIONAL_ID',
    'NATIONALIDENTIFIER',
    'NATIONAL_IDENTIFIER',
    'DRIVERSLICENSE',
    'DRIVERS_LICENSE',
    'DRIVER_LICENSE',
    'DRIVERLICENSE',
    'PASSPORT',
    'AADHAAR',
    'AADHAR'
];

const BIASED_TERMS = /\b(((black|white)\s*list\w*)|((black|brown)\s*out\w*)|(s[l]aves?\b))/i; // [l] stops this line matching itself
const STANDARD_OBJECTS = new Set<string>(['Contact', 'Account', 'User', 'Campaign']);
const LEVELS = new Set<string>(['Public', 'Internal', 'Confidential', 'Restricted', 'MissionCritical']);
const COMPLIANCE = new Set<string>(['CCPA', 'COPPA', 'GDPR', 'HIPAA', 'PCI', 'PersonalInfo', 'PII']);
const EVENT_TYPES = new Set<string>(['Checkbox', 'Date', 'DateTime', 'Number', 'Text', 'LongText']);
const METADATA_TYPES = new Set<string>([
    'Checkbox',
    'Date',
    'DateTime',
    'Email',
    'Number',
    'Percent',
    'Phone',
    'Picklist',
    'Text',
    'TextArea',
    'LongText',
    'Url'
]);
const SETTING_TYPES = new Set<string>([
    'Checkbox',
    'Currency',
    'Date',
    'DateTime',
    'Email',
    'Number',
    'Percent',
    'Phone',
    'Text',
    'TextArea',
    'Url'
]);
export const SAMPLE_KINDS = new Set<string>([
    'ageBelow',
    'byAge',
    'copy',
    'guardian',
    'household',
    'sampleKey',
    'blank',
    'bool',
    'city',
    'code',
    'company',
    'const',
    'country',
    'currentUser',
    'date',
    'datetime',
    'derived',
    'difference',
    'digest',
    'email',
    'firstName',
    'fullName',
    'geo',
    'ip',
    'lastName',
    'list',
    'number',
    'offset',
    'paragraph',
    'parent',
    'pattern',
    'phone',
    'pick',
    'picks',
    'postalCode',
    'sentence',
    'sequence',
    'state',
    'street',
    'time',
    'timeZone',
    'url',
    'userAgent',
    'words'
]);
const LETTER_NEEDS: Readonly<Record<string, string>> = { C: 'R', E: 'R', D: 'RE', V: 'R', M: 'REDV' };
const MAX_HISTORY = 20;
const MAX_MASTERS = 2;
const MAX_LABEL = 40;
const MAX_HELP = 510;
const MAX_DESCRIPTION = 1000;
const MAX_RELATIONSHIP_NAME = 40;
const MAX_BUILDER_PUBLIC = 19;
const MAX_FACTORY_PUBLIC = 19;

/** True when Code Analyzer's ProtectSensitiveData rule would flag this field on this object. */
export function isFlaggedName(object: ObjectDef, field: FieldDef): boolean {
    const name = field.apiName.toUpperCase();
    if (PRIVACY_WORDS.some((word) => name.includes(word))) {
        return true;
    }
    const checked =
        object.kind === 'object' ||
        ((object.kind === 'metadata' || object.kind === 'setting') && object.visibility !== 'Protected');
    return checked && SECRET_WORDS.some((word) => name.includes(word));
}

class Problems {
    readonly list: string[] = [];

    add(where: string, message: string): void {
        this.list.push(`${where}: ${message}`);
    }

    text(where: string, value: string | undefined, max: number): void {
        if (value === undefined) {
            return;
        }
        if (value.length > max) {
            this.add(where, `is ${value.length} characters; the limit is ${max}`);
        }
        if (BIASED_TERMS.test(value)) {
            this.add(where, `uses a term Code Analyzer flags for implicit bias: "${value}"`);
        }
    }
}

function checkObjectNames(object: ObjectDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}`;
    const suffix: Record<string, string> = { object: '__c', setting: '__c', metadata: '__mdt', event: '__e' };
    const expected = suffix[object.kind];
    if (object.kind === 'standard') {
        if (!STANDARD_OBJECTS.has(object.apiName)) {
            problems.add(where, 'is not a standard object the generator knows');
        }
    } else if (!object.apiName.startsWith('PW_') || expected === undefined || !object.apiName.endsWith(expected)) {
        problems.add(where, `must start with PW_ and end with ${expected ?? 'a known suffix'}`);
    }
    problems.text(`${where}.label`, object.label, MAX_LABEL);
    problems.text(`${where}.plural`, object.plural, MAX_LABEL);
    problems.text(`${where}.description`, object.description, MAX_DESCRIPTION);
    if (object.nameField?.type === 'AutoNumber' && object.nameField.format === undefined) {
        problems.add(where, 'an AutoNumber name needs a format');
    }
    if (isDataObject(object) && object.kind === 'object' && object.nameField === undefined) {
        problems.add(where, 'needs a name field');
    }
}

function checkFieldBasics(object: ObjectDef, field: FieldDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}.${field.apiName}`;
    if (!field.standard && (!field.apiName.startsWith('PW_') || !field.apiName.endsWith('__c'))) {
        problems.add(where, 'custom fields must start with PW_ and end with __c');
    }
    if (!field.standard && field.apiName.replace(/__c$/, '').includes('__')) {
        problems.add(where, 'has a double underscore inside the name');
    }
    if (isFlaggedName(object, field)) {
        problems.add(where, "contains a word Code Analyzer's ProtectSensitiveData rule flags; rename it");
    }
    problems.text(`${where}.label`, field.label, MAX_LABEL);
    problems.text(`${where}.help`, field.help, MAX_HELP);
    problems.text(`${where}.description`, field.description, MAX_DESCRIPTION);
    problems.text(`${where}.relationshipLabel`, field.relationshipLabel, 80);
    for (const value of field.values) {
        problems.text(`${where}.values`, value.value, 255);
        problems.text(`${where}.values`, value.label, 255);
    }
    if (field.sensitive !== undefined) {
        if (!LEVELS.has(field.sensitive.level)) {
            problems.add(where, `sensitive level "${field.sensitive.level}" is not one of ${[...LEVELS].join(', ')}`);
        }
        for (const group of field.sensitive.compliance) {
            if (!COMPLIANCE.has(group)) {
                problems.add(where, `compliance group "${group}" is not one of ${[...COMPLIANCE].join(', ')}`);
            }
        }
    }
}

function checkFieldShape(model: Model, object: ObjectDef, field: FieldDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}.${field.apiName}`;
    if (field.type === 'Text' && (field.length === undefined || field.length < 1 || field.length > 255)) {
        problems.add(where, 'Text needs a length from 1 to 255');
    }
    if (
        (field.type === 'LongText' || field.type === 'Html') &&
        (field.length === undefined || field.length < 256 || field.length > 131072)
    ) {
        problems.add(where, 'long text needs a length from 256 to 131072');
    }
    if ((field.type === 'LongText' || field.type === 'Html') && field.required) {
        problems.add(where, 'long text cannot be required in metadata; check it in Apex or the wizard instead');
    }
    if (['Number', 'Currency', 'Percent'].includes(field.type)) {
        const precision = field.precision ?? 0;
        if (precision < 1 || precision > 18 || (field.scale ?? 0) > precision) {
            problems.add(where, 'needs precision 1 to 18 and scale no larger than precision');
        }
    }
    if ((field.type === 'Picklist' || field.type === 'MultiPicklist') && field.values.length === 0) {
        problems.add(where, 'a picklist needs values');
    }
    if (field.values.length > 0 && field.defaultValue !== undefined) {
        if (!field.values.some((value) => value.value === field.defaultValue)) {
            problems.add(where, `default "${String(field.defaultValue)}" is not one of the values`);
        }
    }
    if (field.type === 'Lookup' || field.type === 'MasterDetail') {
        const target = field.referenceTo ?? '';
        if (!model.byName.has(target) && !STANDARD_OBJECTS.has(target)) {
            problems.add(where, `points at ${target}, which the score does not define`);
        }
        if (field.relationshipName === undefined) {
            if (!field.standard) {
                problems.add(where, 'needs a relationshipName');
            }
        } else if (
            field.relationshipName.length > MAX_RELATIONSHIP_NAME ||
            !/^[A-Za-z]\w*$/.test(field.relationshipName)
        ) {
            problems.add(where, 'relationshipName must be letters, numbers, and underscores, 40 or fewer');
        }
        if (field.type === 'MasterDetail' && field.required) {
            problems.add(where, 'master-detail fields are always required; drop required');
        }
    }
    if (field.type === 'Formula' && field.formula === undefined) {
        problems.add(where, 'a formula field needs a formula');
    }
    if (isComputed(field) && (field.required || field.defaultValue !== undefined || field.factory !== undefined)) {
        problems.add(where, 'computed fields cannot be required or have a default or factory value');
    }
    if (field.type === 'Rollup') {
        checkRollup(model, object, field, problems);
    }
    if (field.type === 'Checkbox' && field.required) {
        problems.add(where, 'checkboxes cannot be required');
    }
}

function checkRollup(model: Model, object: ObjectDef, field: FieldDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}.${field.apiName}`;
    const rollup = field.rollup;
    if (rollup === undefined) {
        problems.add(where, 'a rollup field needs a rollup block');
        return;
    }
    const child = model.byName.get(rollup.child);
    if (child === undefined || !masterDetailFields(child).some((md) => md.referenceTo === object.apiName)) {
        problems.add(where, `${rollup.child} has no master-detail field to ${object.apiName}`);
        return;
    }
    if (rollup.op !== 'count' && !child.fields.some((childField) => childField.apiName === rollup.field)) {
        problems.add(where, `${rollup.op} needs a field on ${rollup.child}`);
    }
    for (const [filterField, values] of rollup.where) {
        const target = child.fields.find((childField) => childField.apiName === filterField);
        if (target === undefined) {
            problems.add(where, `filter field ${filterField} is not on ${rollup.child}`);
        } else if (values.some((value) => !target.values.some((option) => option.value === value))) {
            problems.add(where, `filter on ${filterField} uses a value that is not in its picklist`);
        }
    }
}

function checkKindRules(object: ObjectDef, field: FieldDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}.${field.apiName}`;
    const allowed =
        object.kind === 'event'
            ? EVENT_TYPES
            : object.kind === 'metadata'
              ? METADATA_TYPES
              : object.kind === 'setting'
                ? SETTING_TYPES
                : undefined;
    if (allowed !== undefined && !allowed.has(field.type)) {
        problems.add(where, `${field.type} fields are not allowed on a ${object.kind}`);
    }
    if (field.history && !isDataObject(object)) {
        problems.add(where, 'history tracking only works on data objects');
    }
    if (field.history && object.kind === 'standard') {
        problems.add(
            where,
            'a package cannot turn on history for a standard object, so its fields cannot track history'
        );
    }
    if (isDataObject(object) && object.sampleCount > 0 && field.sample === undefined) {
        problems.add(where, 'needs a sample rule');
    }
    if (field.sample !== undefined && !SAMPLE_KINDS.has(field.sample.kind)) {
        problems.add(where, `unknown sample kind "${field.sample.kind}"`);
    }
}

function checkObjectRules(model: Model, object: ObjectDef, problems: Problems): void {
    const where = `${object.sourceFile}: ${object.apiName}`;
    const history = allFields(object).filter((field) => field.history).length;
    if (history > MAX_HISTORY) {
        problems.add(where, `tracks history on ${history} fields; the limit is ${MAX_HISTORY}`);
    }
    const masters = masterDetailFields(object);
    if (masters.length > MAX_MASTERS) {
        problems.add(where, `has ${masters.length} master-detail fields; the limit is ${MAX_MASTERS}`);
    }
    if (object.kind === 'object' && masters.length > 0 !== (object.sharing === 'ControlledByParent')) {
        problems.add(where, 'objects with a master-detail field must use ControlledByParent sharing, and only they');
    }
    for (const reason of object.sharingReasons) {
        if (!/^PW_[A-Za-z0-9_]+__c$/.test(reason.name)) {
            problems.add(where, `sharing reason ${reason.name} must be an API name like PW_Chapter_Member__c`);
        }
        if (object.sharing !== 'Private' && object.sharing !== 'Read') {
            problems.add(where, `sharing reason ${reason.name} needs Private or Read sharing`);
        }
    }
    if (object.kind === 'object' && object.sharing === undefined) {
        problems.add(where, 'needs a sharing model');
    }
    for (const master of masters) {
        const target = model.byName.get(master.referenceTo ?? '');
        if (target !== undefined && target.kind !== 'object') {
            problems.add(where, `master-detail to ${target.apiName} must point at a custom object`);
        }
    }
    const apiNames = new Set(allFields(object).map((field) => field.apiName));
    for (const name of object.sampleUnique) {
        const field = allFields(object).find((candidate) => candidate.apiName === name);
        if (field?.referenceTo === undefined) {
            problems.add(where, `sample.unique names ${name}, which is not a lookup or master-detail field here`);
        }
    }
    for (const name of object.factoryWith) {
        if (!apiNames.has(name)) {
            problems.add(where, `factory.with names ${name}, which is not a field here`);
        }
    }
    for (const helper of object.helpers) {
        if (!apiNames.has(helper.field)) {
            problems.add(where, `factory helper ${helper.name} sets ${helper.field}, which is not a field here`);
        }
    }
    for (const record of object.records) {
        for (const [field, value] of record.values) {
            const target = object.fields.find((candidate) => candidate.apiName === field);
            if (target === undefined) {
                problems.add(where, `record ${record.developerName} sets ${field}, which is not a field here`);
            } else if (target.values.length > 0 && !target.values.some((option) => option.value === value)) {
                problems.add(
                    where,
                    `record ${record.developerName} sets ${field} to "${String(value)}", not a picklist value`
                );
            }
        }
        problems.text(`${where}.records.${record.developerName}.label`, record.label, MAX_LABEL);
    }
    if (object.records.length > 0 && object.kind !== 'metadata') {
        problems.add(where, 'only custom metadata types can carry records');
    }
}

function checkAccess(
    model: Model,
    object: ObjectDef,
    sets: ReadonlyMap<string, PermissionSetDef>,
    problems: Problems
): void {
    const where = `${object.sourceFile}: ${object.apiName}.access`;
    for (const [alias, letters] of object.access) {
        const permissionSet = sets.get(alias);
        if (permissionSet === undefined) {
            problems.add(where, `"${alias}" is not a permission set in permission-sets.yaml`);
            continue;
        }
        if (permissionSet.noDataAccess && letters.size > 0) {
            problems.add(where, `${permissionSet.apiName} must have no object access`);
        }
        if (object.kind === 'metadata' || object.kind === 'setting') {
            if ([...letters].some((letter) => letter !== 'R')) {
                problems.add(where, `${alias}: custom metadata and settings take only R`);
            }
            continue;
        }
        if (object.kind === 'event') {
            if ([...letters].some((letter) => letter !== 'C' && letter !== 'R')) {
                problems.add(where, `${alias}: platform events take only C and R`);
            }
            if (letters.has('C') && !letters.has('R')) {
                problems.add(where, `${alias}: C needs R`);
            }
            continue;
        }
        for (const letter of letters) {
            for (const needed of LETTER_NEEDS[letter] ?? '') {
                if (!letters.has(needed as 'R')) {
                    problems.add(where, `${alias}: ${letter} needs ${needed}`);
                }
            }
        }
        if (alias === 'portal' && (letters.has('V') || letters.has('M'))) {
            problems.add(where, 'portal users cannot have View All or Modify All');
        }
        for (const master of masterDetailFields(object)) {
            const parent = model.byName.get(master.referenceTo ?? '');
            const parentLetters = parent?.access.get(alias);
            if (letters.size > 0 && !parentLetters?.has('R')) {
                problems.add(
                    where,
                    `${alias} reads ${object.apiName} but cannot read its master ${master.referenceTo ?? ''}`
                );
            }
            for (const letter of ['V', 'M'] as const) {
                if (letters.has(letter) && !parentLetters?.has(letter)) {
                    problems.add(where, `${alias}: ${letter} here needs ${letter} on ${master.referenceTo ?? ''}`);
                }
            }
        }
        if (
            object.apiName === 'Contact' &&
            letters.has('R') &&
            !model.byName.get('Account')?.access.get(alias)?.has('R')
        ) {
            problems.add(where, `${alias} reads Contact, so it must read Account too`);
        }
    }
    for (const field of allFields(object)) {
        for (const alias of field.access.keys()) {
            if (alias !== '*' && !sets.has(alias)) {
                problems.add(`${where}.${field.apiName}`, `"${alias}" is not a permission set`);
            }
        }
    }
}

function checkRelationshipNames(model: Model, problems: Problems): void {
    const seen = new Map<string, string>();
    for (const object of model.objects) {
        for (const field of object.fields) {
            if (field.relationshipName === undefined || field.referenceTo === undefined) {
                continue;
            }
            const key = `${field.referenceTo}.${field.relationshipName.toLowerCase()}`;
            const owner = `${object.apiName}.${field.apiName}`;
            const previous = seen.get(key);
            if (previous !== undefined) {
                problems.add(
                    owner,
                    `relationship name ${field.relationshipName} on ${field.referenceTo} is also used by ${previous}`
                );
            }
            seen.set(key, owner);
        }
    }
}

/** Fields the factory fills with a new parent record when a test does not supply one. */
export function autoParentFields(object: ObjectDef): readonly FieldDef[] {
    return object.fields.filter(
        (field) =>
            field.type === 'MasterDetail' ||
            (field.type === 'Lookup' && (field.required || field.factoryCreate) && field.referenceTo !== 'User')
    );
}

function checkFactoryGraph(model: Model, problems: Problems): void {
    const visiting = new Set<string>();
    const done = new Set<string>();
    const visit = (name: string, path: readonly string[]): void => {
        if (done.has(name)) {
            return;
        }
        if (visiting.has(name)) {
            problems.add('factory', `parents loop: ${[...path, name].join(' -> ')}`);
            return;
        }
        visiting.add(name);
        const object = model.byName.get(name);
        for (const field of object === undefined ? [] : autoParentFields(object)) {
            visit(field.referenceTo ?? '', [...path, name]);
        }
        visiting.delete(name);
        done.add(name);
    };
    for (const object of model.objects) {
        visit(object.apiName, []);
    }
}

/** Public members a typed builder will have; Code Analyzer's ExcessivePublicCount allows 20. */
export function builderPublicCount(object: ObjectDef): number {
    const fixed = 7;
    return fixed + builderWithFields(object).length + object.helpers.length;
}

/** Fields that get a typed with-method on the builder. */
export function builderWithFields(object: ObjectDef): readonly FieldDef[] {
    const names = new Set<string>([...autoParentFields(object).map((field) => field.apiName), ...object.factoryWith]);
    return allFields(object)
        .filter((field) => names.has(field.apiName))
        .sort((a, b) => (a.apiName < b.apiName ? -1 : 1));
}

/**
 * A Network's `networkMemberGroups` accepts only plain permission sets, and Salesforce makes someone a
 * site member only when that set is assigned to them directly (inside a group it does not count). The
 * set grants nothing itself, ships in the portal package, and stays out of every group, so no admin is
 * led to think the group alone makes a member.
 */
function checkNetworkMember(model: Model, set: PermissionSetDef, problems: Problems): void {
    if (!set.networkMember) {
        return;
    }
    const where = `permission-sets.yaml ${set.alias}`;
    if (set.group) {
        problems.add(where, 'networkMember must be a plain permission set: a Network cannot name a group');
    }
    if (set.package !== 'portal') {
        problems.add(where, 'networkMember must ship in the portal package (package: portal)');
    }
    if (!set.noDataAccess) {
        problems.add(where, 'networkMember must grant nothing (noDataAccess: true)');
    }
    const groups = model.permissionSets.filter((other) => other.group && other.includes.includes(set.alias));
    if (groups.length > 0) {
        problems.add(
            where,
            `networkMember must be assigned directly, not through ${groups.map((group) => group.apiName).join(', ')}: a set inside a group does not make a site member`
        );
    }
}

/** Runs every check and returns the problems found, sorted. */
/**
 * A restriction rule names a custom object the score defines, a custom permission it defines, and a
 * filter of one field of that object compared with the running user (A46).
 */
function checkRestrictionRules(model: Model, problems: Problems): void {
    const permissions = new Set(model.customPermissions.map((permission) => permission.name));
    for (const rule of model.restrictionRules) {
        const where = `permission-sets.yaml restrictionRules.${rule.name}`;
        const object = model.byName.get(rule.object);
        if (object === undefined || object.kind === 'standard') {
            problems.add(where, `${rule.object} is not a custom object in the score`);
        }
        if (!permissions.has(rule.customPermission)) {
            problems.add(where, `${rule.customPermission} is not in customPermissions`);
        }
        const field = /^(\w+)\s*=\s*\$User\.Id$/.exec(rule.recordFilter)?.[1];
        if (field === undefined || !object?.fields.some((item) => item.apiName === field)) {
            problems.add(where, 'recordFilter must be one field of the object = $User.Id');
        }
    }
}

export function validate(model: Model): string[] {
    const problems = new Problems();
    const sets = new Map(model.permissionSets.map((set) => [set.alias, set]));
    for (const set of model.permissionSets) {
        // Salesforce caps permission set and group descriptions at 255 characters and labels at 80.
        if (set.description.length > 255) {
            problems.add(`permission-sets.yaml ${set.alias}`, 'description is longer than 255 characters');
        }
        if (set.label.length > 80) {
            problems.add(`permission-sets.yaml ${set.alias}`, 'label is longer than 80 characters');
        }
        checkNetworkMember(model, set, problems);
    }
    checkRestrictionRules(model, problems);
    for (const object of model.objects) {
        checkObjectNames(object, problems);
        checkObjectRules(model, object, problems);
        checkAccess(model, object, sets, problems);
        for (const field of allFields(object)) {
            checkFieldBasics(object, field, problems);
            checkFieldShape(model, object, field, problems);
            checkKindRules(object, field, problems);
        }
        if (isDataObject(object) && builderPublicCount(object) > MAX_BUILDER_PUBLIC) {
            problems.add(
                object.apiName,
                'the factory builder would have more than 19 public methods; trim factory.with'
            );
        }
    }
    for (const area of model.areas) {
        const builders = area.objects.filter(isDataObject).length;
        if (builders > MAX_FACTORY_PUBLIC) {
            problems.add(area.sourceFile, 'more than 19 objects in one area; split the area');
        }
    }
    checkRelationshipNames(model, problems);
    checkFactoryGraph(model, problems);
    return problems.list.sort();
}
