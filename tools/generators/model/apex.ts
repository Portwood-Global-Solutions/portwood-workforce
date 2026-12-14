// Writes PW_TestDataFactory: an engine, one builder class per area, the entry class, and its test.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import type { AreaDef, FieldDef, Model, ObjectDef } from './model.ts';
import { ScoreError, allFields, baseName, compare, isDataObject } from './model.ts';
import { METADATA_ROOT, generatedHeader } from './metadata.ts';
import { autoParentFields, builderWithFields } from './validate.ts';
import { xmlDocument } from './xml.ts';

export const API_VERSION = '67.0';
const CLASSES = `${METADATA_ROOT}/classes`;
const ENTRY = 'PW_TestDataFactory';
const ENGINE = 'PW_TestDataFactoryEngine';
/** The engine's helper for parents and rows (A45), so neither class reaches PMD's complexity level. */
const PARENTS = 'PW_TestDataFactoryParents';
const TEST = 'PW_TestDataFactoryTest';

/**
 * The factory classes hold no test methods, but Salesforce requires @IsTest on test-only code, and
 * PMD's ApexUnitTestClassShouldHaveRunRelevantTestsAnnotation asks every @IsTest class to say when
 * it runs under the RunRelevantTests test level. Every test depends on the factory, so it is critical.
 */
const FACTORY_ANNOTATION = '@IsTest(critical=true)';
const DOC_WIDTH = 100;
const BULK_OBJECTS: readonly string[] = [
    'Contact',
    'PW_Shift__c',
    'PW_Assignment__c',
    'PW_Time_Entry__c',
    'PW_Registration__c',
    'PW_Application__c'
];

function pascal(name: string): string {
    return baseName(name)
        .split(/[_-]/)
        .filter((part) => part.length > 0)
        .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
        .join('');
}

function camel(name: string): string {
    const value = pascal(name);
    return value.charAt(0).toLowerCase() + value.slice(1);
}

/** Apex class holding the builders for an area. */
export function areaClass(area: string): string {
    return `${ENTRY}${pascal(area)}`;
}

function builderClass(object: ObjectDef): string {
    return `${pascal(object.apiName)}Builder`;
}

function wrap(text: string, indent: string, first: string): string[] {
    const lines: string[] = [];
    let line = `${indent}${first}`;
    for (const word of text
        .replace(/\*\//g, '* /')
        .split(/\s+/)
        .filter((part) => part.length > 0)) {
        if (line.length + word.length + 1 > DOC_WIDTH && line.trim() !== first.trim()) {
            lines.push(line);
            line = `${indent} * ${word}`;
        } else {
            line = line.endsWith(' ') ? `${line}${word}` : `${line} ${word}`;
        }
    }
    lines.push(line);
    return lines;
}

/** An ApexDoc block. */
function doc(indent: string, description: string, params: readonly string[] = [], returns?: string): string[] {
    return [
        `${indent}/**`,
        ...wrap(description, indent, ' * @description'),
        ...params.map((param) => `${indent} * @param ${param}`),
        ...(returns === undefined ? [] : [`${indent} * @return ${returns}`]),
        `${indent} */`
    ];
}

function apexString(text: string): string {
    return `'${text.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
}

function apexParamType(field: FieldDef): string {
    switch (field.type) {
        case 'Lookup':
        case 'MasterDetail':
            return 'Id';
        case 'Number':
        case 'Currency':
        case 'Percent':
            return 'Decimal';
        case 'Checkbox':
            return 'Boolean';
        case 'Date':
            return 'Date';
        case 'DateTime':
            return 'Datetime';
        case 'Time':
            return 'Time';
        default:
            return 'String';
    }
}

function sobjectName(object: ObjectDef): string {
    return object.apiName;
}

const TOKEN = /\{(n|u|digest)\}/;

/** Turns a factory expression from the score into an engine call. */
function engineCall(fieldName: string, expression: string): string {
    const trimmed = expression.trim();
    if (trimmed === '{n}') {
        return `.bySequence(${apexString(fieldName)})`;
    }
    const quoted = /^'(.*)'$/s.exec(trimmed);
    if (quoted?.[1] !== undefined && TOKEN.test(quoted[1])) {
        return `.byPattern(${apexString(fieldName)}, ${trimmed})`;
    }
    return `.byDefault(${apexString(fieldName)}, ${trimmed})`;
}

/** A default for a required field that the score gives no factory value. */
function requiredDefault(field: FieldDef): string | undefined {
    const token = field.unique ? '{u}' : '{n}';
    switch (field.type) {
        case 'Picklist': {
            const value = field.defaultValue ?? field.values[0]?.value;
            return value === undefined ? undefined : apexString(String(value));
        }
        case 'Text':
        case 'LongText':
        case 'TextArea':
        case 'Html':
            return apexString(`${field.label} ${token}`.slice(0, Math.max(field.length ?? 255, 8)));
        case 'Email':
            return apexString(`pw.test${token}@example.org`);
        case 'Phone':
            return apexString('(312) 555-0100');
        case 'Url':
            return apexString('https://example.org');
        case 'Number':
        case 'Currency':
        case 'Percent':
            return '1';
        case 'Date':
            return 'Date.today()';
        case 'DateTime':
            return 'Datetime.now()';
        case 'Time':
            return 'Time.newInstance(9, 0, 0, 0)';
        default:
            return undefined;
    }
}

/**
 * A39: a join object whose unique pair (sample.unique) is a parent and a field every factory record shares,
 * such as Chapter Staff's Chapter and its Staff Member (the running user), gets its own parent per record;
 * with one shared parent a second record would repeat the pair, and a rule that refuses duplicates fails it.
 * When every field of the pair is a parent, the records keep sharing their parents as before.
 */
export function ownParentFields(object: ObjectDef, parents: ReadonlySet<string>): ReadonlySet<string> {
    const unique = object.sampleUnique;
    if (unique.length < 2 || unique.every((name) => parents.has(name))) {
        return new Set<string>();
    }
    return new Set(unique.filter((name) => parents.has(name)).slice(0, 1));
}

/**
 * A40: object API name to the guard class (PW_<Service>Guard) that keeps its status for Portwood code, from
 * the guards: entries in score/contracts. A guard trigger refuses a record saved past its first status, so
 * the factory turns the guard on around its own inserts. The factory classes are @IsTest, so this is no
 * public hook: only tests can run them.
 */
export function guardedObjects(root: string): Map<string, string> {
    const folder = join(root, 'score/contracts');
    const guarded = new Map<string, string>();
    if (!existsSync(folder)) {
        return guarded;
    }
    for (const file of readdirSync(folder)
        .filter((name) => name.endsWith('.yaml'))
        .sort(compare)) {
        const doc = (parse(readFileSync(join(folder, file), 'utf8')) ?? {}) as {
            service?: unknown;
            objects?: Record<string, unknown>;
            guards?: Record<string, { object?: unknown }>;
        };
        if (typeof doc.service !== 'string' || doc.guards === undefined || doc.guards === null) {
            continue;
        }
        for (const guard of Object.values(doc.guards)) {
            const apiName = doc.objects?.[String(guard?.object ?? '')];
            if (typeof apiName === 'string') {
                guarded.set(apiName, `PW_${doc.service}Guard`);
            }
        }
    }
    return guarded;
}

/**
 * The guarded objects whose guard class is already in the repository (force-app/<package>/<area>/classes or
 * force-app/<package>/main/default/classes). The guard class arrives with its card (PW_ProviderSlotsGuard with
 * PRV-015), and the factory must compile in an org that does not have it yet, so the factory names a guard
 * only once its class is there; a merge that brings the class makes npm run generate add the switch.
 */
export function presentGuards(root: string, guarded: ReadonlyMap<string, string>): Map<string, string> {
    const appRoot = join(root, 'force-app');
    const folders: string[] = [];
    if (existsSync(appRoot)) {
        for (const pkg of readdirSync(appRoot, { withFileTypes: true }).filter((entry) => entry.isDirectory())) {
            folders.push(join(appRoot, pkg.name, 'main/default/classes'));
            for (const area of readdirSync(join(appRoot, pkg.name), { withFileTypes: true })) {
                if (area.isDirectory()) {
                    folders.push(join(appRoot, pkg.name, area.name, 'classes'));
                }
            }
        }
    }
    const present = new Map<string, string>();
    for (const [apiName, guard] of guarded) {
        if (folders.some((folder) => existsSync(join(folder, `${guard}.cls`)))) {
            present.set(apiName, guard);
        }
    }
    return present;
}

/** The inner class of an area's factory that turns one guard on and off. */
function guardSwitchClass(guard: string): string {
    return `${guard.replace(/^PW_/, '')}Switch`;
}

function engineChain(model: Model, object: ObjectDef, guards: ReadonlyMap<string, string>): string[] {
    const calls: string[] = [];
    const guard = guards.get(object.apiName);
    if (guard !== undefined) {
        calls.push(`.byGuard(new ${guardSwitchClass(guard)}())`);
    }
    if (object.nameField?.type === 'Text') {
        const pattern =
            object.nameSample?.kind === 'pattern' ? String(object.nameSample['pattern']) : `${object.label} {n}`;
        calls.push(engineCall('Name', apexString(pattern)));
    }
    const parents = new Set(autoParentFields(object).map((field) => field.apiName));
    const ownParents = ownParentFields(object, parents);
    for (const field of allFields(object)) {
        if (parents.has(field.apiName)) {
            const target = model.byName.get(field.referenceTo ?? '');
            if (target === undefined) {
                throw new ScoreError(`${object.apiName}.${field.apiName}: no builder for ${field.referenceTo ?? ''}`);
            }
            const method = ownParents.has(field.apiName) ? 'byOwnParent' : 'byParent';
            calls.push(
                `.${method}(${apexString(field.apiName)}, ${apexString(`${areaClass(target.area)}.${builderClass(target)}`)})`
            );
            continue;
        }
        const expression = field.factory ?? (field.required ? requiredDefault(field) : undefined);
        if (expression !== undefined) {
            calls.push(engineCall(field.apiName, expression));
        }
    }
    return calls;
}

function withMethod(object: ObjectDef, field: FieldDef): string[] {
    const name = `with${pascal(field.apiName)}`;
    return [
        ...doc('        ', `Sets ${field.apiName} (${field.label}).`, ['value The value to set.'], 'This builder.'),
        `        public ${builderClass(object)} ${name}(${apexParamType(field)} value) {`,
        `            factory.setField(${apexString(field.apiName)}, value);`,
        '            return this;',
        '        }'
    ];
}

function builderBlock(model: Model, object: ObjectDef, guards: ReadonlyMap<string, string>): string[] {
    const type = sobjectName(object);
    const builder = builderClass(object);
    const chain = engineChain(model, object, guards);
    const lines = [
        ...doc('    ', `Builds ${object.label} records (${object.apiName}). ${object.description}`),
        `    public class ${builder} implements ${ENGINE}.Builder {`,
        `        private final ${ENGINE} factory = new ${ENGINE}(${type}.SObjectType)${chain.length === 0 ? ';' : ''}`,
        ...chain.map((call, index) => `            ${call}${index === chain.length - 1 ? ';' : ''}`)
    ];
    for (const field of builderWithFields(object)) {
        lines.push('', ...withMethod(object, field));
    }
    for (const helper of object.helpers) {
        const paramName = helper.param.split(/\s+/)[1] ?? 'value';
        lines.push(
            '',
            ...doc('        ', helper.doc, [`${paramName} The value to use.`], 'This builder.'),
            `        public ${builder} ${helper.name}(${helper.param}) {`,
            `            factory.setField(${apexString(helper.field)}, ${helper.value});`,
            '            return this;',
            '        }'
        );
    }
    lines.push(
        '',
        ...doc(
            '        ',
            'Sets any field by API name.',
            ['field The field API name.', 'value The value to set.'],
            'This builder.'
        ),
        `        public ${builder} put(String field, Object value) {`,
        '            factory.setField(field, value);',
        '            return this;',
        '        }',
        ...(guards.has(object.apiName)
            ? [
                  '',
                  ...doc(
                      '        ',
                      `Saves the next insert without turning ${guards.get(object.apiName) ?? ''} on, as a person saving by hand would, so a test can check the guard refuses it (A41). The insert after it is guarded again.`,
                      [],
                      'This builder.'
                  ),
                  `        public ${builder} unguarded() {`,
                  '            factory.unguarded();',
                  '            return this;',
                  '        }'
              ]
            : []),
        '',
        ...doc('        ', 'Builds one record without saving it.', [], 'The record.'),
        `        public ${type} buildOne() {`,
        '            return buildMany(1)[0];',
        '        }',
        '',
        ...doc('        ', 'Builds records without saving them.', ['count How many records to build.'], 'The records.'),
        `        public List<${type}> buildMany(Integer count) {`,
        `            return (List<${type}>) factory.build(count);`,
        '        }',
        '',
        ...doc('        ', 'Saves one record, making any missing parents first.', [], 'The saved record.'),
        `        public ${type} insertOne() {`,
        '            return insertMany(1)[0];',
        '        }',
        '',
        ...doc(
            '        ',
            'Saves records, making any missing parents first.',
            ['count How many records to save.'],
            'The saved records.'
        ),
        `        public List<${type}> insertMany(Integer count) {`,
        `            return (List<${type}>) factory.insertRecords(count);`,
        '        }',
        '',
        ...doc(
            '        ',
            'Saves one record per row, each row setting its own fields over the defaults.',
            ['rows Field values for each record.'],
            'The saved records.'
        ),
        `        public List<${type}> insertRows(List<Map<SObjectField, Object>> rows) {`,
        `            return (List<${type}>) factory.saveRows(rows);`,
        '        }',
        '',
        ...doc('        ', 'Returns the engine behind this builder.', [], 'The engine.'),
        `        public ${ENGINE} engine() {`,
        '            return factory;',
        '        }',
        '    }'
    );
    return lines;
}

function classFile(lines: readonly string[]): string {
    return `${lines.join('\n')}\n`;
}

function classMeta(): string {
    return xmlDocument(
        'ApexClass',
        [
            ['apiVersion', API_VERSION],
            ['status', 'Active']
        ],
        generatedHeader('score/model/*.yaml')
    );
}

function areaObjects(area: AreaDef): ObjectDef[] {
    return area.objects.filter(isDataObject).sort((a, b) => compare(a.apiName, b.apiName));
}

function areaFile(model: Model, area: AreaDef, guards: ReadonlyMap<string, string>): string {
    const objects = areaObjects(area);
    const lines = [
        `// ${generatedHeader(area.sourceFile)}`,
        ...doc(
            '',
            `Test data builders for ${area.label}: ${area.description} Example: ${areaClass(area.area)}.${camel(objects[0]?.apiName ?? '')}().insertOne().`
        ),
        FACTORY_ANNOTATION,
        `public class ${areaClass(area.area)} {`
    ];
    objects.forEach((object, index) => {
        lines.push(
            ...(index === 0 ? [] : ['']),
            ...doc(
                '    ',
                `Starts ${/^[AEIOU]/i.test(object.label) ? 'an' : 'a'} ${object.label} builder.`,
                [],
                'A new builder.'
            ),
            `    public static ${builderClass(object)} ${camel(object.apiName)}() {`,
            `        return new ${builderClass(object)}();`,
            '    }'
        );
    });
    for (const object of objects) {
        lines.push('', ...builderBlock(model, object, guards));
    }
    const areaGuards = [
        ...new Set(objects.map((object) => guards.get(object.apiName)).filter((guard) => guard !== undefined))
    ].sort(compare);
    for (const guard of areaGuards) {
        lines.push(
            '',
            ...doc(
                '    ',
                `Turns ${guard} on around the factory's inserts (A40), so a test can start a record past its first status. Test-only: this class is @IsTest.`
            ),
            `    private class ${guardSwitchClass(guard)} implements ${ENGINE}.Guard {`,
            ...doc('        ', `Turns ${guard} on.`),
            '        public void turnOn() {',
            `            ${guard}.turnOn();`,
            '        }',
            '',
            ...doc('        ', `Turns ${guard} off.`),
            '        public void turnOff() {',
            `            ${guard}.turnOff();`,
            '        }',
            '    }'
        );
    }
    lines.push('}');
    return classFile(lines);
}

function engineFile(): string {
    const i1 = '    ';
    const i2 = '        ';
    /** The shared body of insertRecords and saveRows: parents first, then the guarded save. */
    const saveBody = (given: string, count: string, rows: string): string[] => [
        `${i2}Set<String> given = ${given};`,
        `${i2}List<SObject> records = build(${count});`,
        `${i2}${PARENTS}.fill(records, ${PARENTS}.makeShared(parents, ownParents, given), ${rows});`,
        `${i2}${PARENTS}.makeOwn(${PARENTS}.only(parents, ownParents), records, given);`,
        `${i2}return saveGuarded(records);`
    ];
    return classFile([
        `// ${generatedHeader('score/model/*.yaml')}`,
        ...doc(
            '',
            'Builds and saves test records for PW_TestDataFactory. It fills required fields, makes missing parent records, and saves in system mode so a test can run as any user. Without sharing because a factory must add child records under parents the running user cannot see.'
        ),
        FACTORY_ANNOTATION,
        `public without sharing class ${ENGINE} {`,
        `${i1}private static Integer sequence = 0;`,
        `${i1}private static String runKey;`,
        '',
        `${i1}private final SObjectType targetType;`,
        `${i1}private final Map<String, Object> defaults = new Map<String, Object>();`,
        `${i1}private final Map<String, String> patterns = new Map<String, String>();`,
        `${i1}private final Set<String> sequences = new Set<String>();`,
        `${i1}private final Map<String, String> parents = new Map<String, String>();`,
        `${i1}private final Set<String> ownParents = new Set<String>();`,
        `${i1}private final Map<String, Object> overrides = new Map<String, Object>();`,
        `${i1}private Guard guard;`,
        `${i1}private Boolean unguardedOnce = false;`,
        '',
        ...doc(i1, 'A typed builder that exposes its engine, so the engine can make parent records.'),
        `${i1}public interface Builder {`,
        ...doc(i2, 'Returns the engine behind the builder.', [], 'The engine.'),
        `${i2}${ENGINE} engine();`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'A Portwood guard the engine turns on around its inserts (A40): an object with a guards: entry in score/contracts, whose trigger refuses a record saved past its first status outside Portwood code.'
        ),
        `${i1}public interface Guard {`,
        ...doc(i2, 'Turns the guard on.'),
        `${i2}void turnOn();`,
        ...doc(i2, 'Turns the guard off.'),
        `${i2}void turnOff();`,
        `${i1}}`,
        '',
        ...doc(i1, 'Creates an engine for one object.', ['targetType The object to build.']),
        `${i1}public ${ENGINE}(SObjectType targetType) {`,
        `${i2}this.targetType = targetType;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Gives a field a fixed value unless a test sets it.',
            ['field The field API name.', 'value The value.'],
            'This engine.'
        ),
        `${i1}public ${ENGINE} byDefault(String field, Object value) {`,
        `${i2}defaults.put(field, value);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Gives a text field a value from a pattern. {n} becomes the record number, {u} a number unique to this run, and {digest} a 64-character hex value.',
            ['field The field API name.', 'pattern The pattern.'],
            'This engine.'
        ),
        `${i1}public ${ENGINE} byPattern(String field, String pattern) {`,
        `${i2}patterns.put(field, pattern);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(i1, 'Gives a number field the record number.', ['field The field API name.'], 'This engine.'),
        `${i1}public ${ENGINE} bySequence(String field) {`,
        `${i2}sequences.add(field);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Turns a Portwood guard on around every insert of this engine (A40).',
            ['guard The guard switch.'],
            'This engine.'
        ),
        `${i1}public ${ENGINE} byGuard(Guard guard) {`,
        `${i2}this.guard = guard;`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Saves the next insert without turning the guard on, as a person saving by hand would (A41). Only that insert: the one after it is guarded again.',
            [],
            'This engine.'
        ),
        `${i1}public ${ENGINE} unguarded() {`,
        `${i2}unguardedOnce = true;`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Makes a parent record for a lookup when a test does not set one.',
            [
                'field The lookup field API name.',
                'builderType The builder class that makes the parent, such as PW_TestDataFactoryPrograms.RoleBuilder.'
            ],
            'This engine.'
        ),
        `${i1}public ${ENGINE} byParent(String field, String builderType) {`,
        `${i2}parents.put(field, builderType);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Like byParent, but each record gets its own parent: for a join object whose pair must be unique while its other field is the same on every record.',
            [
                'field The lookup field API name.',
                'builderType The builder class that makes the parents, such as PW_TestDataFactoryPrograms.ChapterBuilder.'
            ],
            'This engine.'
        ),
        `${i1}public ${ENGINE} byOwnParent(String field, String builderType) {`,
        `${i2}parents.put(field, builderType);`,
        `${i2}ownParents.add(field);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Sets a field on every record this engine builds, over any default.',
            ['field The field API name.', 'value The value.'],
            'This engine.'
        ),
        `${i1}public ${ENGINE} setField(String field, Object value) {`,
        `${i2}overrides.put(field, value);`,
        `${i2}return this;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Builds records without saving them. Parent lookups stay empty unless set.',
            ['count How many records.'],
            'A typed list of records.'
        ),
        `${i1}public List<SObject> build(Integer count) {`,
        `${i2}List<SObject> records = (List<SObject>) Type.forName('List<' + String.valueOf(targetType) + '>').newInstance();`,
        `${i2}for (Integer index = 0; index < count; index++) {`,
        `${i2}    records.add(buildRecord(nextSequence()));`,
        `${i2}}`,
        `${i2}return records;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Saves records in system mode, first making one shared parent for each parent lookup a test did not set (one per record for an own parent).',
            ['count How many records.'],
            'The saved records.'
        ),
        `${i1}public List<SObject> insertRecords(Integer count) {`,
        ...saveBody('new Set<String>(overrides.keySet())', 'count', 'null'),
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Saves one record per row in system mode. Each row sets its own fields over the defaults; a parent is made only for lookups no row sets.',
            ['rows Field values for each record.'],
            'The saved records.'
        ),
        `${i1}public List<SObject> saveRows(List<Map<SObjectField, Object>> rows) {`,
        ...saveBody(`${PARENTS}.given(overrides.keySet(), rows)`, 'rows.size()', 'rows'),
        `${i1}}`,
        '',
        ...doc(i1, 'Returns the next record number for this transaction.', [], 'The next number, starting at 1.'),
        `${i1}public static Integer nextSequence() {`,
        `${i2}sequence++;`,
        `${i2}return sequence;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            "Fills a pattern's {n}, {u}, and {digest} tokens.",
            ['pattern The pattern.', 'recordNumber The record number.'],
            'The filled text.'
        ),
        `${i1}public static String format(String pattern, Integer recordNumber) {`,
        `${i2}String unique = uniquePart() + recordNumber;`,
        `${i2}String digest = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(unique)));`,
        `${i2}return pattern.replace('{n}', String.valueOf(recordNumber)).replace('{u}', unique).replace('{digest}', digest);`,
        `${i1}}`,
        '',
        `${i1}private SObject buildRecord(Integer recordNumber) {`,
        `${i2}SObject record = targetType.newSObject(null, true);`,
        `${i2}for (String field : defaults.keySet()) {`,
        `${i2}    record.put(field, defaults.get(field));`,
        `${i2}}`,
        `${i2}for (String field : patterns.keySet()) {`,
        `${i2}    record.put(field, format(patterns.get(field), recordNumber));`,
        `${i2}}`,
        `${i2}for (String field : sequences) {`,
        `${i2}    record.put(field, Decimal.valueOf(recordNumber));`,
        `${i2}}`,
        `${i2}for (String field : overrides.keySet()) {`,
        `${i2}    record.put(field, overrides.get(field));`,
        `${i2}}`,
        `${i2}return record;`,
        `${i1}}`,
        '',
        `${i1}private List<SObject> saveGuarded(List<SObject> records) {`,
        `${i2}Boolean byHand = unguardedOnce;`,
        `${i2}unguardedOnce = false;`,
        `${i2}if (guard == null || byHand) {`,
        `${i2}    return save(records);`,
        `${i2}}`,
        `${i2}guard.turnOn();`,
        `${i2}try {`,
        `${i2}    return save(records);`,
        `${i2}} finally {`,
        `${i2}    guard.turnOff();`,
        `${i2}}`,
        `${i1}}`,
        '',
        `${i1}private static List<SObject> save(List<SObject> records) {`,
        `${i2}Database.DMLOptions options = new Database.DMLOptions();`,
        `${i2}options.optAllOrNone = true;`,
        `${i2}options.duplicateRuleHeader.allowSave = true;`,
        `${i2}Database.insert(records, options, AccessLevel.SYSTEM_MODE);`,
        `${i2}return records;`,
        `${i1}}`,
        '',
        `${i1}private static String uniquePart() {`,
        `${i2}if (runKey == null) {`,
        `${i2}    runKey = String.valueOf(Math.abs(Math.mod(Crypto.getRandomInteger(), 900000)) + 100000);`,
        `${i2}}`,
        `${i2}return runKey;`,
        `${i1}}`,
        '}'
    ]);
}

/** The engine's parent and row work (A45): it saves nothing itself, so the factory-only rule still names only the two classes that insert. */
function parentsFile(): string {
    const i1 = '    ';
    const i2 = '        ';
    const builder = `${ENGINE}.Builder`;
    return classFile([
        `// ${generatedHeader('score/model/*.yaml')}`,
        ...doc(
            '',
            `Makes the parent records ${ENGINE} needs and copies rows onto built records. Kept apart from the engine so each class stays under Code Analyzer's complexity limit; every save still goes through the engine.`
        ),
        FACTORY_ANNOTATION,
        `public with sharing class ${PARENTS} {`,
        ...doc(
            i1,
            'Lists the fields a test set: the engine overrides and every field any row sets.',
            ['overridden The fields set on the builder.', 'rows Field values for each record.'],
            'The field API names.'
        ),
        `${i1}public static Set<String> given(Set<String> overridden, List<Map<SObjectField, Object>> rows) {`,
        `${i2}Set<String> fields = new Set<String>(overridden);`,
        `${i2}for (Map<SObjectField, Object> row : rows) {`,
        `${i2}    for (SObjectField field : row.keySet()) {`,
        `${i2}        fields.add(String.valueOf(field));`,
        `${i2}    }`,
        `${i2}}`,
        `${i2}return fields;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Saves one shared parent for each parent lookup the test did not set and that is not an own parent.',
            [
                'parents The builder class of each parent lookup.',
                'ownParents The lookups that get one parent per record.',
                'given The fields the test set.'
            ],
            'The new parent Id for each lookup.'
        ),
        `${i1}public static Map<String, Object> makeShared(Map<String, String> parents, Set<String> ownParents, Set<String> given) {`,
        `${i2}Map<String, Object> parentIds = new Map<String, Object>();`,
        `${i2}for (String field : parents.keySet()) {`,
        `${i2}    if (!given.contains(field) && !ownParents.contains(field)) {`,
        `${i2}        ${builder} parent = (${builder}) Type.forName(parents.get(field)).newInstance();`,
        `${i2}        parentIds.put(field, parent.engine().insertRecords(1)[0].Id);`,
        `${i2}    }`,
        `${i2}}`,
        `${i2}return parentIds;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Picks the builder class of each own parent lookup.',
            [
                'parents The builder class of each parent lookup.',
                'ownParents The lookups that get one parent per record.'
            ],
            'The builder class of each own parent lookup.'
        ),
        `${i1}public static Map<String, String> only(Map<String, String> parents, Set<String> ownParents) {`,
        `${i2}Map<String, String> ownBuilders = new Map<String, String>();`,
        `${i2}for (String field : ownParents) {`,
        `${i2}    ownBuilders.put(field, parents.get(field));`,
        `${i2}}`,
        `${i2}return ownBuilders;`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Saves one parent per record for each own parent lookup the test did not set, and puts it on the records.',
            [
                'ownBuilders The builder class of each own parent lookup (see only).',
                'records The built records.',
                'given The fields the test set.'
            ]
        ),
        `${i1}public static void makeOwn(Map<String, String> ownBuilders, List<SObject> records, Set<String> given) {`,
        `${i2}for (String field : ownBuilders.keySet()) {`,
        `${i2}    if (given.contains(field) || records.isEmpty()) {`,
        `${i2}        continue;`,
        `${i2}    }`,
        `${i2}    ${builder} parent = (${builder}) Type.forName(ownBuilders.get(field)).newInstance();`,
        `${i2}    List<SObject> made = parent.engine().insertRecords(records.size());`,
        `${i2}    for (Integer index = 0; index < records.size(); index++) {`,
        `${i2}        records[index].put(field, made[index].Id);`,
        `${i2}    }`,
        `${i2}}`,
        `${i1}}`,
        '',
        ...doc(i1, 'Puts the shared parent Ids on every record, then each row over its record.', [
            'records The built records.',
            'parentIds The shared parent Id for each lookup.',
            'rows Field values for each record, or null.'
        ]),
        `${i1}public static void fill(List<SObject> records, Map<String, Object> parentIds, List<Map<SObjectField, Object>> rows) {`,
        `${i2}for (Integer index = 0; index < records.size(); index++) {`,
        `${i2}    for (String field : parentIds.keySet()) {`,
        `${i2}        records[index].put(field, parentIds.get(field));`,
        `${i2}    }`,
        `${i2}    putRow(records[index], rows == null ? null : rows[index]);`,
        `${i2}}`,
        `${i1}}`,
        '',
        `${i1}private static void putRow(SObject record, Map<SObjectField, Object> row) {`,
        `${i2}if (row == null) {`,
        `${i2}    return;`,
        `${i2}}`,
        `${i2}for (SObjectField field : row.keySet()) {`,
        `${i2}    record.put(field, row.get(field));`,
        `${i2}}`,
        `${i1}}`,
        '}'
    ]);
}

const ROWS = 'List<Map<SObjectField, Object>>';

function builderPath(model: Model, apiName: string): string {
    const object = model.byName.get(apiName);
    if (object === undefined) {
        throw new ScoreError(`shortcut object ${apiName} is not in the score`);
    }
    return `${areaClass(object.area)}.${camel(object.apiName)}()`;
}

/** The create* shortcuts the platform track codes against. */
function shortcutMethods(model: Model): string[] {
    const i1 = '    ';
    const i2 = '        ';
    const rowsShortcut = (method: string, apiName: string, label: string): string[] => [
        '',
        ...doc(
            i1,
            `Saves one ${label} per row; each row sets its own fields.`,
            ['rows Field values for each record.'],
            'The saved records.'
        ),
        `${i1}public static List<${apiName}> ${method}(${ROWS} rows) {`,
        `${i2}return ${builderPath(model, apiName)}.insertRows(rows);`,
        `${i1}}`
    ];
    const setting = model.byName.get('PW_Trigger_Setting__c');
    if (setting === undefined || setting.kind !== 'setting') {
        throw new ScoreError('the score must define the PW_Trigger_Setting__c hierarchy setting');
    }
    return [
        '',
        ...doc(i1, 'Saves contacts with the factory defaults.', ['count How many contacts.'], 'The saved contacts.'),
        `${i1}public static List<Contact> createContacts(Integer count) {`,
        `${i2}return contact().insertMany(count);`,
        `${i1}}`,
        ...rowsShortcut('createContacts', 'Contact', 'contact'),
        '',
        ...doc(i1, 'Saves accounts with the factory defaults.', ['count How many accounts.'], 'The saved accounts.'),
        `${i1}public static List<Account> createAccounts(Integer count) {`,
        `${i2}return account().insertMany(count);`,
        `${i1}}`,
        ...rowsShortcut('createPortalSessions', 'PW_Portal_Session__c', 'portal session'),
        ...rowsShortcut('createLoginChallenges', 'PW_Login_Challenge__c', 'sign-in challenge'),
        ...rowsShortcut('createRateLimitBuckets', 'PW_Rate_Limit_Bucket__c', 'rate limit bucket'),
        '',
        ...doc(
            i1,
            'Saves a Portwood Trigger Setting. It applies to the whole org unless the values set SetupOwnerId.',
            ['values Field values, such as PW_Trigger_Setting__c.PW_Skip_All__c => true.'],
            'The saved setting.'
        ),
        `${i1}public static PW_Trigger_Setting__c createTriggerSetting(Map<SObjectField, Object> values) {`,
        `${i2}${ENGINE} factory = new ${ENGINE}(PW_Trigger_Setting__c.SObjectType)`,
        `${i2}    .byDefault('SetupOwnerId', UserInfo.getOrganizationId());`,
        `${i2}return (PW_Trigger_Setting__c) factory.saveRows(new ${ROWS}{ values })[0];`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            "Saves a user with a profile and Portwood access. Call it before System.runAs, as the test's own user: a user with only Portwood access cannot create users.",
            [
                'profileName The profile name, such as Minimum Access - Salesforce.',
                'accessNames Permission set group names, such as PW_Coordinator, or permission set names, such as PW_Demographics.'
            ],
            'The saved user.'
        ),
        `${i1}public static User createUser(String profileName, List<String> accessNames) {`,
        `${i2}UserBuilder builder = user().withProfile(profileName);`,
        `${i2}for (String name : accessNames) {`,
        `${i2}    builder.withAccess(name);`,
        `${i2}}`,
        `${i2}return builder.insertOne();`,
        `${i1}}`
    ];
}

function entryFile(model: Model): string {
    const i1 = '    ';
    const i2 = '        ';
    const i3 = '            ';
    /** One permission set assignment per user, for a group or a permission set. */
    const assignEach = (target: string): string[] => [
        `${i3}    for (User record : users) {`,
        `${i3}        assignments.add(new PermissionSetAssignment(AssigneeId = record.Id, ${target}));`,
        `${i3}    }`
    ];
    const contact = model.byName.get('Contact');
    const account = model.byName.get('Account');
    if (contact === undefined || account === undefined) {
        throw new ScoreError('the score must define Contact and Account');
    }
    const lines = [
        `// ${generatedHeader('score/model/*.yaml')}`,
        ...doc(
            '',
            'The one place Apex tests get records. Examples: PW_TestDataFactory.contact().withAge(15).insertOne(); PW_TestDataFactoryScheduling.shift().insertMany(200); PW_TestDataFactory.createContacts(5). Builders fill required fields and make missing parents. Each area has a PW_TestDataFactory<Area> class with one builder per object.'
        ),
        FACTORY_ANNOTATION,
        `public class ${ENTRY} {`,
        ...doc(i1, 'Starts a Contact builder.', [], 'A new builder.'),
        `${i1}public static ${areaClass(contact.area)}.${builderClass(contact)} contact() {`,
        `${i2}return new ${areaClass(contact.area)}.${builderClass(contact)}();`,
        `${i1}}`,
        '',
        ...doc(i1, 'Starts an Account builder.', [], 'A new builder.'),
        `${i1}public static ${areaClass(account.area)}.${builderClass(account)} account() {`,
        `${i2}return new ${areaClass(account.area)}.${builderClass(account)}();`,
        `${i1}}`,
        '',
        ...doc(i1, 'Starts a User builder.', [], 'A new builder.'),
        `${i1}public static UserBuilder user() {`,
        `${i2}return new UserBuilder();`,
        `${i1}}`,
        '',
        ...doc(i1, 'Starts a file (ContentVersion) builder.', [], 'A new builder.'),
        `${i1}public static ContentVersionBuilder contentVersion() {`,
        `${i2}return new ContentVersionBuilder();`,
        `${i1}}`
    ];
    lines.push(...shortcutMethods(model));
    lines.push(
        '',
        ...doc(
            i1,
            'Builds test users with a profile and Portwood access: permission set groups (PW_Admin, PW_Coordinator, and the other personas) and add-on permission sets (PW_Demographics).'
        ),
        `${i1}public class UserBuilder {`,
        `${i2}private String profileName = 'Minimum Access - Salesforce';`,
        `${i2}private final List<String> accessNames = new List<String>();`,
        '',
        ...doc(i2, 'Uses another profile.', ['name The profile name.'], 'This builder.'),
        `${i2}public UserBuilder withProfile(String name) {`,
        `${i3}profileName = name;`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Assigns a Portwood permission set group, such as PW_Coordinator.',
            ['name The permission set group API name.'],
            'This builder.'
        ),
        `${i2}public UserBuilder withPermissionSetGroup(String name) {`,
        `${i3}return withAccess(name);`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Assigns a permission set, such as the PW_Demographics add-on.',
            ['name The permission set API name.'],
            'This builder.'
        ),
        `${i2}public UserBuilder withPermissionSet(String name) {`,
        `${i3}return withAccess(name);`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Assigns a permission set group or a permission set by API name; groups are checked first.',
            ['name The group or set API name.'],
            'This builder.'
        ),
        `${i2}public UserBuilder withAccess(String name) {`,
        `${i3}accessNames.add(name);`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(i2, 'Builds the user without saving it.', [], 'The user.'),
        `${i2}public User buildOne() {`,
        `${i3}return buildMany(1)[0];`,
        `${i2}}`,
        '',
        ...doc(i2, 'Builds users without saving them, with one profile query.', ['count How many.'], 'The users.'),
        `${i2}public List<User> buildMany(Integer count) {`,
        `${i3}Profile profile = [SELECT Id FROM Profile WHERE Name = :profileName WITH SYSTEM_MODE LIMIT 1];`,
        `${i3}List<User> users = new List<User>();`,
        `${i3}for (Integer i = 0; i < count; i++) {`,
        `${i3}    users.add(newUser(profile.Id));`,
        `${i3}}`,
        `${i3}return users;`,
        `${i2}}`,
        '',
        `${i2}private User newUser(Id profileId) {`,
        `${i3}String unique = ${ENGINE}.format('{u}', ${ENGINE}.nextSequence());`,
        `${i3}return new User(`,
        `${i3}    ProfileId = profileId,`,
        `${i3}    LastName = 'Tester ' + unique,`,
        `${i3}    Email = 'pw.user' + unique + '@example.org',`,
        `${i3}    Username = 'pw.user' + unique + '.' + UserInfo.getOrganizationId() + '@example.org',`,
        `${i3}    Alias = 'pw' + unique.right(6),`,
        `${i3}    TimeZoneSidKey = 'America/Chicago',`,
        `${i3}    LocaleSidKey = 'en_US',`,
        `${i3}    EmailEncodingKey = 'UTF-8',`,
        `${i3}    LanguageLocaleKey = 'en_US'`,
        `${i3});`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            "Saves the user and assigns its groups and permission sets. Call it before System.runAs, as the test's own user. Runs in its own runAs block so tests can mix user and record inserts. A group's permissions are recalculated first, because a test sees a group only after Salesforce works out its combined access.",
            [],
            'The saved user.'
        ),
        `${i2}public User insertOne() {`,
        `${i3}return insertMany(1)[0];`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Saves many users with the same access in one insert, and their assignments in a second (A22: for tests that need hundreds of users).',
            ['count How many.'],
            'The saved users.'
        ),
        `${i2}public List<User> insertMany(Integer count) {`,
        `${i3}List<User> users = buildMany(count);`,
        `${i3}System.runAs(new User(Id = UserInfo.getUserId())) {`,
        `${i3}    Database.insert(users, AccessLevel.SYSTEM_MODE);`,
        `${i3}    Database.insert(assignmentsFor(users), AccessLevel.SYSTEM_MODE);`,
        `${i3}}`,
        `${i3}return users;`,
        `${i2}}`,
        '',
        `${i2}private List<PermissionSetAssignment> assignmentsFor(List<User> users) {`,
        `${i3}List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();`,
        `${i3}Set<String> found = new Set<String>();`,
        `${i3}List<Id> groupIds = new List<Id>();`,
        `${i3}for (PermissionSetGroup permissionGroup : [SELECT Id, DeveloperName FROM PermissionSetGroup WHERE DeveloperName IN :accessNames WITH SYSTEM_MODE]) {`,
        `${i3}    groupIds.add(permissionGroup.Id);`,
        `${i3}    found.add(permissionGroup.DeveloperName);`,
        ...assignEach('PermissionSetGroupId = permissionGroup.Id'),
        `${i3}}`,
        `${i3}if (!groupIds.isEmpty()) {`,
        `${i3}    Test.calculatePermissionSetGroup(groupIds);`,
        `${i3}}`,
        `${i3}for (PermissionSet permissionSet : [SELECT Id, Name FROM PermissionSet WHERE Name IN :accessNames AND Name NOT IN :found AND IsOwnedByProfile = false AND PermissionSetGroupId = null WITH SYSTEM_MODE]) {`,
        `${i3}    found.add(permissionSet.Name);`,
        ...assignEach('PermissionSetId = permissionSet.Id'),
        `${i3}}`,
        `${i3}if (!found.containsAll(accessNames)) {`,
        `${i3}    throw new IllegalArgumentException('Unknown permission set group or permission set in ' + String.join(accessNames, ', '));`,
        `${i3}}`,
        `${i3}return assignments;`,
        `${i2}}`,
        `${i1}}`,
        '',
        ...doc(
            i1,
            'Builds test files (ContentVersion). A file linked to a record also gets its ContentDocumentLink, which Salesforce makes from First Publish Location.'
        ),
        `${i1}public class ContentVersionBuilder {`,
        `${i2}private String title;`,
        `${i2}private String extension = 'txt';`,
        `${i2}private Blob body = Blob.valueOf('Portwood test file');`,
        `${i2}private Id linkedTo;`,
        '',
        ...doc(i2, 'Sets the title.', ['value The title.'], 'This builder.'),
        `${i2}public ContentVersionBuilder withTitle(String value) {`,
        `${i3}title = value;`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Sets the file name extension, such as pdf or jpg.',
            ['value The extension, without the dot.'],
            'This builder.'
        ),
        `${i2}public ContentVersionBuilder withExtension(String value) {`,
        `${i3}extension = value;`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(i2, 'Sets the file contents.', ['value The contents.'], 'This builder.'),
        `${i2}public ContentVersionBuilder withBody(Blob value) {`,
        `${i3}body = value;`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Makes the contents this many kilobytes, for size limit tests.',
            ['kilobytes The size in KB.'],
            'This builder.'
        ),
        `${i2}public ContentVersionBuilder withSizeKb(Integer kilobytes) {`,
        `${i3}body = Blob.valueOf('x'.repeat(kilobytes * 1024));`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(
            i2,
            'Links the file to a record through First Publish Location.',
            ['recordId The record.'],
            'This builder.'
        ),
        `${i2}public ContentVersionBuilder linkedTo(Id recordId) {`,
        `${i3}linkedTo = recordId;`,
        `${i3}return this;`,
        `${i2}}`,
        '',
        ...doc(i2, 'Builds files without saving them.', ['count How many.'], 'The files.'),
        `${i2}public List<ContentVersion> buildMany(Integer count) {`,
        `${i3}List<ContentVersion> files = new List<ContentVersion>();`,
        `${i3}for (Integer i = 0; i < count; i++) {`,
        `${i3}    String name = title == null ? ${ENGINE}.format('Test file {u}', ${ENGINE}.nextSequence()) : title;`,
        `${i3}    files.add(new ContentVersion(Title = name, PathOnClient = name + '.' + extension, VersionData = body, FirstPublishLocationId = linkedTo));`,
        `${i3}}`,
        `${i3}return files;`,
        `${i2}}`,
        '',
        ...doc(i2, 'Saves one file.', [], 'The saved file.'),
        `${i2}public ContentVersion insertOne() {`,
        `${i3}return insertMany(1)[0];`,
        `${i2}}`,
        '',
        ...doc(i2, 'Saves files in one insert.', ['count How many.'], 'The saved files.'),
        `${i2}public List<ContentVersion> insertMany(Integer count) {`,
        `${i3}List<ContentVersion> files = buildMany(count);`,
        `${i3}Database.insert(files, AccessLevel.SYSTEM_MODE);`,
        `${i3}return files;`,
        `${i2}}`,
        `${i1}}`,
        '}'
    );
    return classFile(lines);
}

/** One @IsTest method whose body runs as the given user. */
function testMethod(
    name: string,
    body: readonly string[],
    runAs = 'adminUser()',
    setup: readonly string[] = []
): string[] {
    return [
        '',
        '    @IsTest',
        `    static void ${name}() {`,
        ...setup.map((line) => `        ${line}`),
        `        System.runAs(${runAs}) {`,
        ...body.map((line) => `            ${line}`),
        '        }',
        '    }'
    ];
}

const rows = (field: string, value: string): string =>
    `new ${ROWS}{ new Map<SObjectField, Object>{ ${field} => ${value} } }`;

function fixedTests(): string[] {
    return [
        ...testMethod('withAgeMakesAMinor', [
            `Contact minor = ${ENTRY}.contact().withAge(15).insertOne();`,
            'Contact saved = [SELECT PW_Is_Minor__c FROM Contact WHERE Id = :minor.Id];',
            "Assert.isTrue(saved.PW_Is_Minor__c, 'A 15-year-old should count as a minor');"
        ]),
        ...testMethod('putOverridesDefaults', [
            "PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('PW_Capacity__c', 9).insertOne();",
            'PW_Shift__c saved = [SELECT PW_Capacity__c FROM PW_Shift__c WHERE Id = :shift.Id];',
            "Assert.areEqual(9, saved.PW_Capacity__c.intValue(), 'put should win over the factory default');"
        ]),
        ...testMethod('shiftRollupsCountConfirmedAssignments', [
            'PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().withCapacity(5).insertOne();',
            "PW_TestDataFactoryScheduling.assignment().withShift(shift.Id).withStatus('Confirmed').insertMany(3);",
            "PW_TestDataFactoryScheduling.assignment().withShift(shift.Id).withStatus('Waitlisted').insertMany(1);",
            'PW_Shift__c saved = [SELECT PW_Filled__c, PW_Waitlist_Count__c, PW_Open_Spots__c FROM PW_Shift__c WHERE Id = :shift.Id];',
            "Assert.areEqual(3, saved.PW_Filled__c.intValue(), 'Filled should count confirmed assignments');",
            "Assert.areEqual(1, saved.PW_Waitlist_Count__c.intValue(), 'Waitlist should count waitlisted assignments');",
            "Assert.areEqual(2, saved.PW_Open_Spots__c.intValue(), 'Open spots should be capacity minus filled');"
        ]),
        ...testMethod(
            'userGetsGroupAndPermissionSet',
            [
                "Assert.areEqual(2, assigned, 'The Portwood group and the add-on set should both be assigned');",
                "Assert.isTrue(Schema.SObjectType.PW_Shift__c.isCreateable(), 'A coordinator should be able to create shifts');",
                "Assert.isTrue(Schema.SObjectType.Contact.fields.PW_Age_Range__c.isUpdateable(), 'PW_Demographics should open the demographic fields');"
            ],
            'coordinator',
            [
                `User coordinator = ${ENTRY}.user().withPermissionSetGroup('PW_Coordinator').withPermissionSet('PW_Demographics').insertOne();`,
                "Integer assigned = [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :coordinator.Id AND PermissionSet.Name LIKE 'PW_%'];"
            ]
        ),
        ...testMethod(
            'usersInsertManyAssignsAccessToEach',
            [
                "Assert.areEqual(3, users.size(), 'insertMany should save the users asked for');",
                "Assert.areEqual(3, assigned, 'Each user should get the Portwood group');"
            ],
            'adminUser()',
            [
                `List<User> users = ${ENTRY}.user().withPermissionSetGroup('PW_Coordinator').insertMany(3);`,
                "Integer assigned = [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId IN :users AND PermissionSetGroup.DeveloperName = 'PW_Coordinator'];"
            ]
        ),
        ...testMethod('contentVersionLinksToItsRecord', [
            `Contact person = ${ENTRY}.contact().insertOne();`,
            `ContentVersion file = ${ENTRY}.contentVersion().withExtension('pdf').withSizeKb(2).linkedTo(person.Id).insertOne();`,
            'ContentVersion saved = [SELECT ContentDocumentId, ContentSize FROM ContentVersion WHERE Id = :file.Id];',
            'Integer links = [SELECT COUNT() FROM ContentDocumentLink WHERE ContentDocumentId = :saved.ContentDocumentId AND LinkedEntityId = :person.Id];',
            "Assert.areEqual(2048, saved.ContentSize, 'withSizeKb should set the file size');",
            "Assert.areEqual(1, links, 'linkedTo should link the file to the record');"
        ]),
        ...testMethod(
            'demographicsStayHiddenWithoutTheirSet',
            [
                "Assert.isTrue(Schema.SObjectType.Contact.fields.PW_Volunteer_Status__c.isAccessible(), 'A coordinator should see Volunteer Status');",
                "Assert.isFalse(Schema.SObjectType.Contact.fields.PW_Age_Range__c.isAccessible(), 'Demographic fields need PW_Demographics');"
            ],
            `${ENTRY}.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' })`
        ),
        ...testMethod('buildDoesNotSave', [
            'List<PW_Program__c> programs = PW_TestDataFactoryPrograms.program().buildMany(3);',
            "Assert.areEqual(3, programs.size(), 'buildMany should return the records asked for');",
            "Assert.isNull(programs[0].Id, 'buildMany should not save');"
        ]),
        ...testMethod(
            'shortcutsSaveRecords',
            [
                'List<SObject> records = new List<SObject>();',
                `records.addAll((List<SObject>) ${ENTRY}.createContacts(2));`,
                `records.addAll((List<SObject>) ${ENTRY}.createContacts(${rows('Contact.LastName', "'Rivera'")}));`,
                `records.addAll((List<SObject>) ${ENTRY}.createAccounts(1));`,
                'Id contactId = records[0].Id;',
                `records.addAll((List<SObject>) ${ENTRY}.createPortalSessions(${rows('PW_Portal_Session__c.PW_Contact__c', 'contactId')}));`,
                `records.addAll((List<SObject>) ${ENTRY}.createLoginChallenges(${rows('PW_Login_Challenge__c.PW_Contact__c', 'contactId')}));`,
                `records.addAll((List<SObject>) ${ENTRY}.createRateLimitBuckets(${rows('PW_Rate_Limit_Bucket__c.PW_Count__c', '3')}));`,
                `records.add(${ENTRY}.createTriggerSetting(new Map<SObjectField, Object>{ PW_Trigger_Setting__c.PW_Skip_All__c => true }));`,
                'records.add(lead);',
                "Assert.areEqual(9, records.size(), 'Each shortcut should return its records');",
                "Assert.areEqual(0, unsaved(records), 'Every shortcut record should have an Id');",
                "Assert.areEqual('Rivera', ((Contact) records[2]).LastName, 'A row value should win over the default');",
                "Assert.isTrue(PW_Trigger_Setting__c.getOrgDefaults().PW_Skip_All__c, 'The org-wide trigger setting should be saved');"
            ],
            'adminUser()',
            [`User lead = ${ENTRY}.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Shift_Lead' });`]
        )
    ];
}

/** Every factory class, for the factory test's testFor list. */
function factoryClasses(model: Model): string[] {
    const areas = model.areas.filter((area) => areaObjects(area).length > 0).map((area) => areaClass(area.area));
    return [ENTRY, ENGINE, ...areas].sort();
}

function testFile(model: Model): string {
    const lines = [
        `// ${generatedHeader('score/model/*.yaml')}`,
        ...doc('', 'Proves every PW_TestDataFactory builder saves records, including 200-record bulk saves.'),
        `@IsTest(testFor='${factoryClasses(model)
            .map((name) => `ApexClass:${name}`)
            .join(', ')}')`,
        `private class ${TEST} {`
    ];
    for (const area of model.areas.filter((item) => areaObjects(item).length > 0)) {
        const objects = areaObjects(area);
        lines.push(
            ...testMethod(`${camel(area.area)}BuildersSaveRecords`, [
                'List<SObject> records = new List<SObject>();',
                'Test.startTest();',
                ...objects.map(
                    (object) =>
                        `records.addAll((List<SObject>) ${areaClass(area.area)}.${camel(object.apiName)}().insertMany(2));`
                ),
                'Test.stopTest();',
                `Assert.areEqual(${objects.length * 2}, records.size(), ${apexString(`${area.label}: every builder should save two records`)});`,
                `Assert.areEqual(0, unsaved(records), ${apexString(`${area.label}: every record should have an Id`)});`
            ])
        );
    }
    for (const apiName of BULK_OBJECTS) {
        const object = model.byName.get(apiName);
        if (object === undefined) {
            throw new ScoreError(`bulk test object ${apiName} is not in the score`);
        }
        lines.push(
            ...testMethod(`${camel(object.apiName)}BuilderSaves200`, [
                'Test.startTest();',
                `List<SObject> records = (List<SObject>) ${builderPath(model, apiName)}.insertMany(200);`,
                'Test.stopTest();',
                `Assert.areEqual(200, records.size(), ${apexString(`${object.label}: the bulk save should return 200 records`)});`,
                `Assert.areEqual(0, unsaved(records), ${apexString(`${object.label}: every record should have an Id`)});`
            ])
        );
    }
    lines.push(
        ...fixedTests(),
        '',
        '    private static User adminUser() {',
        `        return ${ENTRY}.user().withPermissionSetGroup('PW_Admin').insertOne();`,
        '    }',
        '',
        '    private static Integer unsaved(List<SObject> records) {',
        '        Integer count = 0;',
        '        for (SObject record : records) {',
        '            if (record.Id == null) {',
        '                count++;',
        '            }',
        '        }',
        '        return count;',
        '    }',
        '}'
    );
    return classFile(lines);
}

/** Every factory class and its meta file. */
export function apexFiles(model: Model, guards: ReadonlyMap<string, string> = new Map()): Map<string, string> {
    const files = new Map<string, string>();
    const add = (name: string, body: string): void => {
        files.set(`${CLASSES}/${name}.cls`, body);
        files.set(`${CLASSES}/${name}.cls-meta.xml`, classMeta());
    };
    add(ENGINE, engineFile());
    add(PARENTS, parentsFile());
    add(ENTRY, entryFile(model));
    add(TEST, testFile(model));
    for (const area of model.areas.filter((item) => areaObjects(item).length > 0)) {
        add(areaClass(area.area), areaFile(model, area, guards));
    }
    return files;
}
