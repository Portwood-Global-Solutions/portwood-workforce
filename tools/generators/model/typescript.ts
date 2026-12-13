// Writes the Console's TypeScript record types and the shared React test fixtures.
import type { FieldDef, Model, ObjectDef } from './model.ts';
import { allFields, baseName, compare, isDataObject } from './model.ts';
import { METADATA_ROOT, generatedHeader } from './metadata.ts';
import type { FixtureRecord, FixtureValue } from './samples.ts';
import { FIXTURE_TODAY, FIXTURE_USER_ID, buildFixtures } from './samples.ts';

const CONSOLE_SRC = `${METADATA_ROOT}/uiBundles/PW_Console/src`;
export const RECORDS_FILE = `${CONSOLE_SRC}/api/generated/records.ts`;
export const FIXTURES_FILE = `${CONSOLE_SRC}/test/fixtures/index.ts`;
const PRINT_WIDTH = 80;

function pascal(apiName: string): string {
    return baseName(apiName)
        .split('_')
        .filter((part) => part.length > 0)
        .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
        .join('');
}

function camel(apiName: string): string {
    const name = pascal(apiName);
    return name.charAt(0).toLowerCase() + name.slice(1);
}

function constant(text: string): string {
    return text.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toUpperCase();
}

/** The TypeScript interface name for an object. */
export function typeName(object: ObjectDef): string {
    const suffix: Record<string, string> = { event: 'Event', metadata: 'Metadata' };
    const base = pascal(object.apiName);
    const end = suffix[object.kind] ?? 'Record';
    return base.endsWith(end) ? base : `${base}${end}`;
}

function picklistTypeName(object: ObjectDef, field: FieldDef): string {
    return `${pascal(object.apiName)}${pascal(field.apiName)}`;
}

function comment(text: string, indent: string): string {
    return `${indent}/** ${text.replace(/\*\//g, '* /')} */`;
}

function tsType(object: ObjectDef, field: FieldDef): string {
    if (field.type === 'Picklist') {
        return picklistTypeName(object, field);
    }
    if (field.type === 'Lookup' || field.type === 'MasterDetail') {
        return 'SalesforceId';
    }
    if (field.type === 'Location') {
        return 'GeoLocation';
    }
    const kind = field.type === 'Formula' ? (field.formulaType ?? 'Text') : field.type;
    if (['Number', 'Currency', 'Percent', 'Rollup'].includes(kind)) {
        return 'number';
    }
    return kind === 'Checkbox' ? 'boolean' : 'string';
}

function nullable(field: FieldDef): boolean {
    const checkbox = field.type === 'Checkbox' || (field.type === 'Formula' && field.formulaType === 'Checkbox');
    return !(field.required || field.type === 'MasterDetail' || checkbox);
}

function arrayLiteral(prefix: string, items: readonly string[], suffix: string): string {
    const oneLine = `${prefix}[${items.join(', ')}]${suffix}`;
    if (oneLine.length <= PRINT_WIDTH) {
        return oneLine;
    }
    return [`${prefix}[`, ...items.map((item) => `  ${item},`), `]${suffix}`].join('\n');
}

function picklistBlocks(object: ObjectDef): string[] {
    return allFields(object)
        .filter((field) => field.type === 'Picklist' || field.type === 'MultiPicklist')
        .map((field) => {
            const name = picklistTypeName(object, field);
            const values = field.values.map((value) => JSON.stringify(value.value));
            const constName = `${constant(name)}_VALUES`;
            const lines = [
                comment(`${field.label} values on ${object.label} (${object.apiName}.${field.apiName}).`, ''),
                arrayLiteral(`export const ${constName} = `, values, ' as const;')
            ];
            if (field.type === 'Picklist') {
                lines.push(
                    comment(`One ${field.label} value on ${object.label}.`, ''),
                    `export type ${name} = (typeof ${constName})[number];`
                );
            }
            return lines.join('\n');
        });
}

function systemMembers(object: ObjectDef): string[] {
    const members: string[] = [];
    if (object.kind === 'event') {
        return members;
    }
    if (object.kind === 'metadata') {
        return [
            comment('Record name.', '  '),
            '  DeveloperName: string;',
            comment('Record label.', '  '),
            '  MasterLabel: string;'
        ];
    }
    members.push(comment('Record Id.', '  '), '  Id: SalesforceId;');
    if (object.kind === 'setting') {
        return [
            ...members,
            comment('The org, profile, or user the setting applies to.', '  '),
            '  SetupOwnerId: SalesforceId;'
        ];
    }
    if (!object.standardFields.some((field) => field.apiName === 'Name')) {
        members.push(comment(object.nameField?.label ?? 'Name.', '  '), '  Name: string;');
    }
    if (object.sharing !== 'ControlledByParent') {
        members.push(comment('Owner.', '  '), '  OwnerId: SalesforceId;');
    }
    return members;
}

function interfaceBlock(object: ObjectDef): string {
    const members = [...systemMembers(object)];
    for (const field of allFields(object)) {
        members.push(
            comment(`${field.label}. ${field.help}`, '  '),
            `  ${field.apiName}: ${tsType(object, field)}${nullable(field) ? ' | null' : ''};`
        );
    }
    return [
        comment(`${object.label} (${object.apiName}). ${object.description}`, ''),
        `export interface ${typeName(object)} {`,
        ...members,
        '}'
    ].join('\n');
}

function recordsFile(model: Model): string {
    const names = model.objects.map((object) => `  ${camel(object.apiName)}: ${JSON.stringify(object.apiName)},`);
    const blocks = [
        `// ${generatedHeader('score/model/*.yaml')}`,
        comment('An 18-character Salesforce record Id.', '') + '\nexport type SalesforceId = string;',
        [
            comment('A Location field value.', ''),
            'export interface GeoLocation {',
            '  latitude: number;',
            '  longitude: number;',
            '}'
        ].join('\n'),
        ...model.objects.flatMap((object) => [...picklistBlocks(object), interfaceBlock(object)]),
        [
            comment('API name of every object in the model, by short name.', ''),
            'export const OBJECT_API_NAMES = {',
            ...names,
            '} as const;'
        ].join('\n')
    ];
    return `${blocks.join('\n\n')}\n`;
}

function literal(value: FixtureValue): string {
    if (value === null) {
        return 'null';
    }
    if (typeof value === 'object') {
        return `{ latitude: ${value.latitude}, longitude: ${value.longitude} }`;
    }
    return typeof value === 'string' ? JSON.stringify(value) : String(value);
}

function recordLiteral(record: FixtureRecord, keys: readonly string[]): string[] {
    return [
        '  {',
        ...keys.filter((key) => record.has(key)).map((key) => `    ${key}: ${literal(record.get(key) ?? null)},`),
        '  },'
    ];
}

function fixtureKeys(object: ObjectDef): string[] {
    const keys: string[] = [];
    if (object.kind === 'metadata') {
        keys.push('DeveloperName', 'MasterLabel');
    } else {
        keys.push('Id');
        if (!object.standardFields.some((field) => field.apiName === 'Name')) {
            keys.push('Name');
        }
        if (object.sharing !== 'ControlledByParent') {
            keys.push('OwnerId');
        }
    }
    return [...keys, ...allFields(object).map((field) => field.apiName)];
}

function metadataFixtures(object: ObjectDef): FixtureRecord[] {
    return object.records.map((item) => {
        const record: FixtureRecord = new Map<string, FixtureValue>([
            ['DeveloperName', item.developerName],
            ['MasterLabel', item.label]
        ]);
        for (const field of object.fields) {
            const fallback = field.type === 'Checkbox' ? (field.defaultValue ?? false) : (field.defaultValue ?? null);
            record.set(field.apiName, item.values.get(field.apiName) ?? fallback);
        }
        return record;
    });
}

function fixturesFile(model: Model): string {
    const built = buildFixtures(model);
    const objects = model.objects.filter(
        (object) => (isDataObject(object) && (built.get(object.apiName)?.length ?? 0) > 0) || object.records.length > 0
    );
    const imports = objects.map((object) => typeName(object)).sort(compare);
    const blocks = [
        `// ${generatedHeader('score/model/*.yaml')}`,
        ['import type {', ...imports.map((name) => `  ${name},`), '} from "../../api/generated/records";'].join('\n'),
        [
            comment('The day fixtures treat as today. Freeze the clock to this date in tests that compare dates.', ''),
            `export const FIXTURE_TODAY = ${JSON.stringify(FIXTURE_TODAY)};`
        ].join('\n'),
        [
            comment('The user Id fixtures use for owners and staff lookups.', ''),
            `export const FIXTURE_USER_ID = ${JSON.stringify(FIXTURE_USER_ID)};`
        ].join('\n'),
        [
            comment('Copies a fixture with some fields changed.', ''),
            'export function fixture<T extends object>(base: T, overrides: Partial<T> = {}): T {',
            '  return { ...base, ...overrides };',
            '}'
        ].join('\n'),
        ...objects.map((object) => {
            const records = object.kind === 'metadata' ? metadataFixtures(object) : (built.get(object.apiName) ?? []);
            const keys = fixtureKeys(object);
            return [
                comment(`${object.label} fixtures.`, ''),
                `export const ${camel(object.apiName)}Fixtures: readonly ${typeName(object)}[] = [`,
                ...records.flatMap((record) => recordLiteral(record, keys)),
                '];'
            ].join('\n');
        })
    ];
    return `${blocks.join('\n\n')}\n`;
}

/** records.ts and the fixtures module. */
export function typescriptFiles(model: Model): Map<string, string> {
    return new Map([
        [RECORDS_FILE, recordsFile(model)],
        [FIXTURES_FILE, fixturesFile(model)]
    ]);
}
