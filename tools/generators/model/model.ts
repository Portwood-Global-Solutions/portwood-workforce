// Reads score/model/*.yaml and turns it into one typed, normalized model that every writer uses.
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';

export type AccessLetter = 'C' | 'R' | 'E' | 'D' | 'V' | 'M';
export type ObjectKind = 'object' | 'standard' | 'setting' | 'metadata' | 'event';
export type SharingModel = 'Private' | 'Read' | 'ReadWrite' | 'ControlledByParent';
export type FieldAccessLevel = 'none' | 'read' | 'edit';
export type FieldType =
    | 'Text'
    | 'LongText'
    | 'Html'
    | 'TextArea'
    | 'Number'
    | 'Currency'
    | 'Percent'
    | 'Checkbox'
    | 'Date'
    | 'DateTime'
    | 'Time'
    | 'Email'
    | 'Phone'
    | 'Url'
    | 'Picklist'
    | 'MultiPicklist'
    | 'Lookup'
    | 'MasterDetail'
    | 'Formula'
    | 'Rollup'
    | 'Location';
export type FormulaType = 'Number' | 'Checkbox' | 'Text' | 'Date' | 'DateTime' | 'Currency' | 'Percent';
export type RollupOp = 'count' | 'sum' | 'min' | 'max';
export type ScalarValue = string | number | boolean;

export interface SampleRule {
    readonly kind: string;
    readonly [option: string]: unknown;
}

export interface PicklistValue {
    readonly value: string;
    readonly label: string;
}

export interface Sensitivity {
    readonly level: string;
    readonly compliance: readonly string[];
}

export interface RollupSpec {
    readonly op: RollupOp;
    readonly child: string;
    readonly field?: string;
    readonly where: ReadonlyMap<string, readonly string[]>;
}

export interface FieldDef {
    readonly apiName: string;
    readonly objectApiName: string;
    readonly standard: boolean;
    readonly type: FieldType;
    readonly length?: number;
    readonly precision?: number;
    readonly scale?: number;
    readonly visibleLines?: number;
    readonly formulaType?: FormulaType;
    readonly label: string;
    readonly help: string;
    readonly description?: string;
    readonly required: boolean;
    readonly defaultValue?: ScalarValue;
    readonly values: readonly PicklistValue[];
    readonly unique: boolean;
    readonly externalId: boolean;
    readonly history: boolean;
    readonly referenceTo?: string;
    readonly relationshipName?: string;
    readonly relationshipLabel?: string;
    readonly formula?: string;
    readonly blankAs?: 'zero' | 'blank';
    readonly rollup?: RollupSpec;
    readonly sensitive?: Sensitivity;
    readonly access: ReadonlyMap<string, FieldAccessLevel>;
    readonly systemManaged: boolean;
    readonly staffOnly: boolean;
    readonly staffOnlyEdit: boolean;
    readonly apexOnly: boolean;
    readonly group?: string;
    readonly factoryCreate: boolean;
    readonly factory?: string;
    readonly sample?: SampleRule;
}

export interface FactoryHelper {
    readonly name: string;
    readonly param: string;
    readonly field: string;
    readonly value: string;
    readonly doc: string;
}

export interface MetadataRecord {
    readonly developerName: string;
    readonly label: string;
    readonly values: ReadonlyMap<string, ScalarValue>;
}

export interface NameField {
    readonly type: 'Text' | 'AutoNumber';
    readonly label: string;
    readonly format?: string;
}

export interface ObjectDef {
    readonly apiName: string;
    readonly area: string;
    readonly sourceFile: string;
    readonly kind: ObjectKind;
    readonly label: string;
    readonly plural: string;
    readonly description: string;
    readonly nameField?: NameField;
    readonly sharing?: SharingModel;
    readonly reparentable: boolean;
    readonly access: ReadonlyMap<string, ReadonlySet<AccessLetter>>;
    readonly sampleCount: number;
    readonly fixtureCount: number;
    readonly nameSample?: SampleRule;
    readonly factoryWith: readonly string[];
    readonly helpers: readonly FactoryHelper[];
    readonly fields: readonly FieldDef[];
    readonly standardFields: readonly FieldDef[];
    readonly visibility?: 'Public' | 'Protected';
    readonly settingType?: 'Hierarchy' | 'List';
    readonly publishBehavior?: 'PublishImmediately' | 'PublishAfterCommit';
    readonly records: readonly MetadataRecord[];
}

export interface AreaDef {
    readonly area: string;
    readonly label: string;
    readonly description: string;
    readonly sourceFile: string;
    readonly objects: readonly ObjectDef[];
}

export interface PermissionSetDef {
    readonly alias: string;
    readonly apiName: string;
    readonly label: string;
    readonly description: string;
    readonly noDataAccess: boolean;
    readonly fieldGroups: readonly string[];
    /** The package folder the set ships in: `core` (default) or `portal` (it grants portal classes). */
    readonly package: 'core' | 'portal';
}

export interface Model {
    readonly areas: readonly AreaDef[];
    readonly objects: readonly ObjectDef[];
    readonly permissionSets: readonly PermissionSetDef[];
    readonly byName: ReadonlyMap<string, ObjectDef>;
}

export const SCORE_DIR = 'score/model';
const PERMISSION_SET_FILE = 'permission-sets.yaml';
const ADMIN_DEFAULT: readonly AccessLetter[] = ['C', 'R', 'E', 'D', 'V', 'M'];
const ACCESS_LETTERS = new Set<string>(['C', 'R', 'E', 'D', 'V', 'M']);
const FIELD_ACCESS_LEVELS = new Set<string>(['none', 'read', 'edit']);

type Raw = Readonly<Record<string, unknown>>;

/** Thrown for any score that cannot be read; the message names the file and key. */
export class ScoreError extends Error {}

function isRecord(value: unknown): value is Raw {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function record(value: unknown, where: string): Raw {
    if (!isRecord(value)) {
        throw new ScoreError(`${where}: expected a map`);
    }
    return value;
}

function optRecord(value: unknown, where: string): Raw {
    return value === undefined ? {} : record(value, where);
}

function str(value: unknown, where: string): string {
    if (typeof value !== 'string' || value.trim() === '') {
        throw new ScoreError(`${where}: expected text`);
    }
    return value;
}

function optStr(value: unknown, where: string): string | undefined {
    return value === undefined ? undefined : str(value, where);
}

function optBool(value: unknown, where: string): boolean {
    if (value === undefined) {
        return false;
    }
    if (typeof value !== 'boolean') {
        throw new ScoreError(`${where}: expected true or false`);
    }
    return value;
}

function optNum(value: unknown, where: string): number | undefined {
    if (value === undefined) {
        return undefined;
    }
    if (typeof value !== 'number') {
        throw new ScoreError(`${where}: expected a number`);
    }
    return value;
}

function scalar(value: unknown, where: string): ScalarValue {
    if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') {
        return value;
    }
    throw new ScoreError(`${where}: expected text, a number, or true/false`);
}

function strList(value: unknown, where: string): string[] {
    if (value === undefined) {
        return [];
    }
    if (!Array.isArray(value)) {
        throw new ScoreError(`${where}: expected a list`);
    }
    return value.map((item, index) => str(item, `${where}[${index}]`));
}

function sampleRule(value: unknown, where: string): SampleRule | undefined {
    if (value === undefined) {
        return undefined;
    }
    const raw = record(value, where);
    return { ...raw, kind: str(raw['kind'], `${where}.kind`) };
}

/** Turns PW_Lead_Contact__c into "Lead Contact". */
export function labelFromApiName(apiName: string): string {
    return baseName(apiName).replace(/_/g, ' ');
}

/** Turns PW_Lead_Contact__c into Lead_Contact, and Contact into Contact. */
export function baseName(apiName: string): string {
    return apiName.replace(/^PW_/, '').replace(/__(c|mdt|e)$/, '');
}

interface ParsedType {
    readonly type: FieldType;
    readonly args: readonly string[];
}

function parseType(text: string, where: string): ParsedType {
    const match = /^(\w+)(?:\(([^)]*)\))?$/.exec(text.trim());
    if (!match || match[1] === undefined) {
        throw new ScoreError(`${where}: cannot read type "${text}"`);
    }
    const args = match[2] === undefined ? [] : match[2].split(',').map((arg) => arg.trim());
    const known: readonly string[] = [
        'Text',
        'LongText',
        'Html',
        'TextArea',
        'Number',
        'Currency',
        'Percent',
        'Checkbox',
        'Date',
        'DateTime',
        'Time',
        'Email',
        'Phone',
        'Url',
        'Picklist',
        'MultiPicklist',
        'Lookup',
        'MasterDetail',
        'Formula',
        'Rollup',
        'Location'
    ];
    if (!known.includes(match[1])) {
        throw new ScoreError(`${where}: unknown type "${match[1]}"`);
    }
    return { type: match[1] as FieldType, args };
}

function intArg(args: readonly string[], index: number, where: string): number | undefined {
    const arg = args[index];
    if (arg === undefined) {
        return undefined;
    }
    const value = Number.parseInt(arg, 10);
    if (Number.isNaN(value)) {
        throw new ScoreError(`${where}: "${arg}" is not a whole number`);
    }
    return value;
}

function picklistValues(value: unknown, where: string): PicklistValue[] {
    if (value === undefined) {
        return [];
    }
    if (!Array.isArray(value)) {
        throw new ScoreError(`${where}: expected a list of values`);
    }
    return value.map((item, index) => {
        if (typeof item === 'string') {
            return { value: item, label: item };
        }
        const raw = record(item, `${where}[${index}]`);
        const itemValue = str(raw['value'], `${where}[${index}].value`);
        return { value: itemValue, label: optStr(raw['label'], `${where}[${index}].label`) ?? itemValue };
    });
}

function fieldAccess(value: unknown, where: string): Map<string, FieldAccessLevel> {
    const result = new Map<string, FieldAccessLevel>();
    for (const [alias, level] of Object.entries(optRecord(value, where))) {
        if (typeof level !== 'string' || !FIELD_ACCESS_LEVELS.has(level)) {
            throw new ScoreError(`${where}.${alias}: expected none, read, or edit`);
        }
        result.set(alias, level as FieldAccessLevel);
    }
    return result;
}

function rollupSpec(value: unknown, where: string): RollupSpec {
    const raw = record(value, where);
    const op = str(raw['op'], `${where}.op`);
    if (op !== 'count' && op !== 'sum' && op !== 'min' && op !== 'max') {
        throw new ScoreError(`${where}.op: expected count, sum, min, or max`);
    }
    const where2 = new Map<string, string[]>();
    for (const [field, values] of Object.entries(optRecord(raw['where'], `${where}.where`))) {
        where2.set(field, strList(values, `${where}.where.${field}`));
    }
    const field = optStr(raw['field'], `${where}.field`);
    return {
        op,
        child: str(raw['child'], `${where}.child`),
        ...(field === undefined ? {} : { field }),
        where: where2
    };
}

function sensitivity(value: unknown, where: string): Sensitivity | undefined {
    if (value === undefined) {
        return undefined;
    }
    const raw = record(value, where);
    return {
        level: str(raw['level'], `${where}.level`),
        compliance: strList(raw['compliance'], `${where}.compliance`)
    };
}

function readField(objectApiName: string, apiName: string, value: unknown, standard: boolean, where: string): FieldDef {
    const raw = record(value, where);
    const parsed = parseType(str(raw['type'], `${where}.type`), `${where}.type`);
    const args = parsed.args;
    let length: number | undefined;
    let precision: number | undefined;
    let scale: number | undefined;
    let visibleLines: number | undefined;
    let referenceTo: string | undefined;
    let formulaType: FormulaType | undefined;
    switch (parsed.type) {
        case 'Text':
        case 'LongText':
        case 'Html':
            length = intArg(args, 0, `${where}.type`);
            break;
        case 'Number':
        case 'Currency':
        case 'Percent':
            precision = intArg(args, 0, `${where}.type`);
            scale = intArg(args, 1, `${where}.type`) ?? 0;
            break;
        case 'MultiPicklist':
            visibleLines = intArg(args, 0, `${where}.type`) ?? 4;
            break;
        case 'Lookup':
        case 'MasterDetail':
            referenceTo = args[0];
            break;
        case 'Formula':
            formulaType = (args[0] ?? 'Text') as FormulaType;
            precision = intArg(args, 1, `${where}.type`);
            scale = intArg(args, 2, `${where}.type`);
            break;
        default:
            break;
    }
    const defaultRaw = raw['default'];
    const blankText = optStr(raw['blankAs'], `${where}.blankAs`);
    const blankAs: 'zero' | 'blank' | undefined = blankText === 'zero' || blankText === 'blank' ? blankText : undefined;
    const optional = {
        ...(length === undefined ? {} : { length }),
        ...(precision === undefined ? {} : { precision }),
        ...(scale === undefined ? {} : { scale }),
        ...(visibleLines === undefined ? {} : { visibleLines }),
        ...(formulaType === undefined ? {} : { formulaType }),
        ...(referenceTo === undefined ? {} : { referenceTo }),
        ...(defaultRaw === undefined ? {} : { defaultValue: scalar(defaultRaw, `${where}.default`) }),
        ...(raw['description'] === undefined ? {} : { description: str(raw['description'], `${where}.description`) }),
        ...(raw['relationshipName'] === undefined
            ? {}
            : { relationshipName: str(raw['relationshipName'], `${where}.relationshipName`) }),
        ...(raw['relationshipLabel'] === undefined
            ? {}
            : { relationshipLabel: str(raw['relationshipLabel'], `${where}.relationshipLabel`) }),
        ...(raw['formula'] === undefined ? {} : { formula: str(raw['formula'], `${where}.formula`) }),
        ...(blankAs === undefined ? {} : { blankAs }),
        ...(raw['rollup'] === undefined ? {} : { rollup: rollupSpec(raw['rollup'], `${where}.rollup`) }),
        ...(raw['group'] === undefined ? {} : { group: str(raw['group'], `${where}.group`) }),
        ...(raw['factory'] === undefined ? {} : { factory: String(scalar(raw['factory'], `${where}.factory`)) })
    };
    const sens = sensitivity(raw['sensitive'], `${where}.sensitive`);
    const sample = sampleRule(raw['sample'], `${where}.sample`);
    return {
        apiName,
        objectApiName,
        standard,
        type: parsed.type,
        label: optStr(raw['label'], `${where}.label`) ?? labelFromApiName(apiName),
        help: str(raw['help'], `${where}.help`),
        required: optBool(raw['required'], `${where}.required`),
        values: picklistValues(raw['values'], `${where}.values`),
        unique: optBool(raw['unique'], `${where}.unique`),
        externalId: optBool(raw['externalId'], `${where}.externalId`),
        history: optBool(raw['history'], `${where}.history`),
        access: fieldAccess(raw['access'], `${where}.access`),
        systemManaged: optBool(raw['systemManaged'], `${where}.systemManaged`),
        staffOnly: optBool(raw['staffOnly'], `${where}.staffOnly`),
        staffOnlyEdit: optBool(raw['staffOnlyEdit'], `${where}.staffOnlyEdit`),
        apexOnly: optBool(raw['apexOnly'], `${where}.apexOnly`),
        factoryCreate: optBool(raw['factoryCreate'], `${where}.factoryCreate`),
        ...optional,
        ...(sens === undefined ? {} : { sensitive: sens }),
        ...(sample === undefined ? {} : { sample })
    };
}

function objectAccess(value: unknown, kind: ObjectKind, where: string): Map<string, Set<AccessLetter>> {
    const result = new Map<string, Set<AccessLetter>>();
    for (const [alias, letters] of Object.entries(optRecord(value, where))) {
        const text = str(letters, `${where}.${alias}`);
        const set = new Set<AccessLetter>();
        // `none` gives the set no access at all, for objects only system-mode Apex may touch (such as a
        // setting that holds a secret). Admin otherwise gets the default access for the object kind.
        if (text === 'none') {
            result.set(alias, set);
            continue;
        }
        for (const letter of text) {
            if (!ACCESS_LETTERS.has(letter)) {
                throw new ScoreError(`${where}.${alias}: "${letter}" is not one of C R E D V M`);
            }
            set.add(letter as AccessLetter);
        }
        result.set(alias, set);
    }
    if (!result.has('admin') && kind !== 'standard') {
        const defaults: Record<string, readonly AccessLetter[]> = {
            event: ['C', 'R'],
            metadata: ['R'],
            setting: ['R']
        };
        result.set('admin', new Set<AccessLetter>(defaults[kind] ?? ADMIN_DEFAULT));
    }
    return result;
}

function helpers(value: unknown, where: string): FactoryHelper[] {
    if (value === undefined) {
        return [];
    }
    if (!Array.isArray(value)) {
        throw new ScoreError(`${where}: expected a list`);
    }
    return value.map((item, index) => {
        const raw = record(item, `${where}[${index}]`);
        const at = `${where}[${index}]`;
        return {
            name: str(raw['name'], `${at}.name`),
            param: str(raw['param'], `${at}.param`),
            field: str(raw['field'], `${at}.field`),
            value: str(raw['value'], `${at}.value`),
            doc: str(raw['doc'], `${at}.doc`)
        };
    });
}

function metadataRecords(value: unknown, where: string): MetadataRecord[] {
    return Object.entries(optRecord(value, where)).map(([developerName, item]) => {
        const raw = record(item, `${where}.${developerName}`);
        const values = new Map<string, ScalarValue>();
        for (const [field, fieldValue] of Object.entries(
            optRecord(raw['values'], `${where}.${developerName}.values`)
        )) {
            values.set(field, scalar(fieldValue, `${where}.${developerName}.values.${field}`));
        }
        return { developerName, label: str(raw['label'], `${where}.${developerName}.label`), values };
    });
}

function readObject(apiName: string, value: unknown, area: string, sourceFile: string): ObjectDef {
    const where = `${sourceFile}: objects.${apiName}`;
    const raw = record(value, where);
    const kindText = optStr(raw['kind'], `${where}.kind`) ?? 'object';
    if (!['object', 'standard', 'setting', 'metadata', 'event'].includes(kindText)) {
        throw new ScoreError(`${where}.kind: unknown kind "${kindText}"`);
    }
    const kind = kindText as ObjectKind;
    const fields = Object.entries(optRecord(raw['fields'], `${where}.fields`)).map(([name, item]) =>
        readField(apiName, name, item, false, `${where}.fields.${name}`)
    );
    const standardFields = Object.entries(optRecord(raw['standardFields'], `${where}.standardFields`)).map(
        ([name, item]) => readField(apiName, name, item, true, `${where}.standardFields.${name}`)
    );
    const sample = optRecord(raw['sample'], `${where}.sample`);
    const factory = optRecord(raw['factory'], `${where}.factory`);
    const nameRaw = raw['name'] === undefined ? undefined : record(raw['name'], `${where}.name`);
    const nameType = nameRaw === undefined ? undefined : str(nameRaw['type'], `${where}.name.type`);
    if (nameType !== undefined && nameType !== 'Text' && nameType !== 'AutoNumber') {
        throw new ScoreError(`${where}.name.type: expected Text or AutoNumber`);
    }
    const nameFormat = nameRaw === undefined ? undefined : optStr(nameRaw['format'], `${where}.name.format`);
    const nameField: NameField | undefined =
        nameRaw === undefined || nameType === undefined
            ? undefined
            : {
                  type: nameType,
                  label: str(nameRaw['label'], `${where}.name.label`),
                  ...(nameFormat === undefined ? {} : { format: nameFormat })
              };
    const sharing = optStr(raw['sharing'], `${where}.sharing`);
    const visibility = optStr(raw['visibility'], `${where}.visibility`);
    const settingType = optStr(raw['settingType'], `${where}.settingType`);
    const publishBehavior = optStr(raw['publishBehavior'], `${where}.publishBehavior`);
    const nameSample = sampleRule(raw['nameSample'], `${where}.nameSample`);
    const label = str(raw['label'], `${where}.label`);
    return {
        apiName,
        area,
        sourceFile,
        kind,
        label,
        plural: optStr(raw['plural'], `${where}.plural`) ?? label,
        description: str(raw['description'], `${where}.description`),
        reparentable: optBool(raw['reparentable'], `${where}.reparentable`),
        access: objectAccess(raw['access'], kind, `${where}.access`),
        sampleCount: optNum(sample['count'], `${where}.sample.count`) ?? 0,
        fixtureCount: optNum(sample['fixtures'], `${where}.sample.fixtures`) ?? 0,
        factoryWith: strList(factory['with'], `${where}.factory.with`),
        helpers: helpers(factory['helpers'], `${where}.factory.helpers`),
        fields,
        standardFields,
        records: metadataRecords(raw['records'], `${where}.records`),
        ...(nameField === undefined ? {} : { nameField }),
        ...(sharing === undefined ? {} : { sharing: sharing as SharingModel }),
        ...(visibility === 'Public' || visibility === 'Protected' ? { visibility } : {}),
        ...(settingType === 'Hierarchy' || settingType === 'List' ? { settingType } : {}),
        ...(publishBehavior === 'PublishImmediately' || publishBehavior === 'PublishAfterCommit'
            ? { publishBehavior }
            : {}),
        ...(nameSample === undefined ? {} : { nameSample })
    };
}

function packageOf(value: unknown, where: string): 'core' | 'portal' {
    if (value === undefined || value === 'core') {
        return 'core';
    }
    if (value === 'portal') {
        return 'portal';
    }
    throw new ScoreError(`${where}: expected core or portal`);
}

function readPermissionSets(root: string): PermissionSetDef[] {
    const file = `${SCORE_DIR}/${PERMISSION_SET_FILE}`;
    const raw = record(parse(readFileSync(join(root, file), 'utf8')), file);
    return Object.entries(record(raw['permissionSets'], `${file}: permissionSets`)).map(([alias, value]) => {
        const where = `${file}: permissionSets.${alias}`;
        const item = record(value, where);
        return {
            alias,
            apiName: str(item['apiName'], `${where}.apiName`),
            label: str(item['label'], `${where}.label`),
            description: str(item['description'], `${where}.description`),
            noDataAccess: optBool(item['noDataAccess'], `${where}.noDataAccess`),
            fieldGroups: strList(item['fieldGroups'], `${where}.fieldGroups`),
            package: packageOf(item['package'], `${where}.package`)
        };
    });
}

/** Reads every area file under score/model and returns the model, objects sorted by API name. */
export function loadModel(root: string): Model {
    const files = readdirSync(join(root, SCORE_DIR))
        .filter((name) => name.endsWith('.yaml') && name !== PERMISSION_SET_FILE)
        .sort();
    const areas: AreaDef[] = files.map((name) => {
        const sourceFile = `${SCORE_DIR}/${name}`;
        const raw = record(parse(readFileSync(join(root, sourceFile), 'utf8')), sourceFile);
        const area = str(raw['area'], `${sourceFile}: area`);
        const objects = Object.entries(record(raw['objects'], `${sourceFile}: objects`)).map(([apiName, value]) =>
            readObject(apiName, value, area, sourceFile)
        );
        return {
            area,
            label: str(raw['label'], `${sourceFile}: label`),
            description: str(raw['description'], `${sourceFile}: description`),
            sourceFile,
            objects
        };
    });
    const objects = areas.flatMap((area) => area.objects).sort((a, b) => compare(a.apiName, b.apiName));
    const byName = new Map<string, ObjectDef>();
    for (const object of objects) {
        if (byName.has(object.apiName)) {
            throw new ScoreError(`${object.sourceFile}: ${object.apiName} is defined twice`);
        }
        byName.set(object.apiName, object);
    }
    return { areas, objects, permissionSets: readPermissionSets(root), byName };
}

/** Plain code-point comparison, so output order never depends on the machine's locale. */
export function compare(a: string, b: string): number {
    if (a === b) {
        return 0;
    }
    return a < b ? -1 : 1;
}

/** Every field on the object that the score describes: standard fields first, then custom fields. */
export function allFields(object: ObjectDef): readonly FieldDef[] {
    return [...object.standardFields, ...object.fields];
}

/** True for objects stored as rows that people own and share: custom objects and standard objects. */
export function isDataObject(object: ObjectDef): boolean {
    return object.kind === 'object' || object.kind === 'standard';
}

/** The master-detail fields on an object, in declaration order. */
export function masterDetailFields(object: ObjectDef): readonly FieldDef[] {
    return object.fields.filter((field) => field.type === 'MasterDetail');
}

/** True when the field holds a value computed by the platform. */
export function isComputed(field: FieldDef): boolean {
    return field.type === 'Formula' || field.type === 'Rollup';
}
