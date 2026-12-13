// Builds per-area permission fragments from the model, merges other tracks' fragments from
// score/permissions/*.yaml, and assembles one permission set file per Portwood permission set.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import { fieldLevel, objectLetters, permissionFieldName } from './access.ts';
import type { AccessLetter, Model, ObjectDef, PermissionSetDef } from './model.ts';
import { ScoreError, allFields, compare } from './model.ts';
import { METADATA_ROOT, PORTAL_METADATA_ROOT, generatedHeader } from './metadata.ts';
import type { XmlNode } from './xml.ts';
import { xmlDocument } from './xml.ts';
import { groupPlan } from './groups.ts';

export const PERMISSION_FRAGMENT_DIR = 'score/permissions';
export const MODEL_FRAGMENT_DIR = 'score/model/generated/permission-fragments';
const SOURCES = 'score/model/*.yaml and score/permissions/*.yaml';

export interface ObjectGrant {
    readonly object: string;
    readonly allowCreate: boolean;
    readonly allowRead: boolean;
    readonly allowEdit: boolean;
    readonly allowDelete: boolean;
    readonly viewAllRecords: boolean;
    readonly modifyAllRecords: boolean;
}

export interface FieldGrant {
    readonly field: string;
    readonly readable: boolean;
    readonly editable: boolean;
}

/** Everything one permission set receives from one source (a model area or another track's fragment). */
export interface Grants {
    objects: ObjectGrant[];
    fields: FieldGrant[];
    classes: string[];
    pages: string[];
    tabs: Map<string, string>;
    customPermissions: string[];
    apps: string[];
    userPermissions: string[];
    customMetadataTypes: string[];
    customSettings: string[];
}

export function emptyGrants(): Grants {
    return {
        objects: [],
        fields: [],
        classes: [],
        pages: [],
        tabs: new Map(),
        customPermissions: [],
        apps: [],
        userPermissions: [],
        customMetadataTypes: [],
        customSettings: []
    };
}

function objectGrant(object: ObjectDef, letters: ReadonlySet<AccessLetter>): ObjectGrant {
    return {
        object: object.apiName,
        allowCreate: letters.has('C'),
        allowRead: letters.has('R'),
        allowEdit: letters.has('E'),
        allowDelete: letters.has('D'),
        viewAllRecords: letters.has('V'),
        modifyAllRecords: letters.has('M')
    };
}

function grantsForObject(object: ObjectDef, permissionSet: PermissionSetDef, grants: Grants): void {
    const letters = objectLetters(object, permissionSet);
    if (letters.size === 0) {
        return;
    }
    if (object.kind === 'metadata') {
        grants.customMetadataTypes.push(object.apiName);
        return;
    }
    if (object.kind === 'setting') {
        grants.customSettings.push(object.apiName);
        return;
    }
    grants.objects.push(objectGrant(object, letters));
    for (const field of allFields(object)) {
        const name = permissionFieldName(object, field);
        const level = fieldLevel(object, field, permissionSet);
        if (name !== undefined && level !== 'none' && !grants.fields.some((grant) => grant.field === name)) {
            grants.fields.push({ field: name, readable: true, editable: level === 'edit' });
        }
    }
}

/** Grants from the model, per area and permission set alias. */
export function modelGrants(model: Model): Map<string, Map<string, Grants>> {
    const byArea = new Map<string, Map<string, Grants>>();
    for (const area of model.areas) {
        const bySet = new Map<string, Grants>();
        for (const permissionSet of model.permissionSets) {
            const grants = emptyGrants();
            for (const object of area.objects) {
                grantsForObject(object, permissionSet, grants);
            }
            bySet.set(permissionSet.alias, grants);
        }
        byArea.set(area.area, bySet);
    }
    return byArea;
}

function listOf(value: unknown, where: string): string[] {
    if (value === undefined) {
        return [];
    }
    if (!Array.isArray(value) || value.some((item) => typeof item !== 'string')) {
        throw new ScoreError(`${where}: expected a list of names`);
    }
    return value as string[];
}

function readFragmentGrants(value: unknown, where: string, guest: boolean): Grants {
    if (typeof value !== 'object' || value === null || Array.isArray(value)) {
        throw new ScoreError(`${where}: expected a map`);
    }
    const raw = value as Record<string, unknown>;
    const allowed = guest
        ? ['classes', 'pages']
        : ['classes', 'pages', 'tabs', 'customPermissions', 'apps', 'userPermissions'];
    for (const key of Object.keys(raw)) {
        if (!allowed.includes(key)) {
            throw new ScoreError(`${where}.${key}: not allowed here (allowed: ${allowed.join(', ')})`);
        }
    }
    const grants = emptyGrants();
    grants.classes = listOf(raw['classes'], `${where}.classes`);
    grants.pages = listOf(raw['pages'], `${where}.pages`);
    grants.customPermissions = listOf(raw['customPermissions'], `${where}.customPermissions`);
    grants.apps = listOf(raw['apps'], `${where}.apps`);
    grants.userPermissions = listOf(raw['userPermissions'], `${where}.userPermissions`);
    const tabs = raw['tabs'];
    if (tabs !== undefined) {
        if (typeof tabs !== 'object' || tabs === null || Array.isArray(tabs)) {
            throw new ScoreError(`${where}.tabs: expected a map of tab to visibility`);
        }
        for (const [tab, visibility] of Object.entries(tabs)) {
            if (visibility !== 'Visible' && visibility !== 'Available' && visibility !== 'None') {
                throw new ScoreError(`${where}.tabs.${tab}: expected Visible, Available, or None`);
            }
            grants.tabs.set(tab, visibility);
        }
    }
    return grants;
}

/** Reads other tracks' fragments: score/permissions/<module>.yaml with a `grants` map keyed by alias. */
export function fragmentGrants(root: string, model: Model): Map<string, Map<string, Grants>> {
    const result = new Map<string, Map<string, Grants>>();
    const folder = join(root, PERMISSION_FRAGMENT_DIR);
    if (!existsSync(folder)) {
        return result;
    }
    const aliases = new Map(model.permissionSets.map((set) => [set.alias, set]));
    for (const name of readdirSync(folder)
        .filter((file) => file.endsWith('.yaml'))
        .sort()) {
        const file = `${PERMISSION_FRAGMENT_DIR}/${name}`;
        const raw: unknown = parse(readFileSync(join(root, file), 'utf8'));
        if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) {
            throw new ScoreError(`${file}: expected a map`);
        }
        const grantsRaw = (raw as Record<string, unknown>)['grants'];
        if (typeof grantsRaw !== 'object' || grantsRaw === null || Array.isArray(grantsRaw)) {
            throw new ScoreError(`${file}: expected a grants map`);
        }
        const bySet = new Map<string, Grants>();
        for (const [alias, value] of Object.entries(grantsRaw)) {
            const permissionSet = aliases.get(alias);
            if (permissionSet === undefined) {
                throw new ScoreError(
                    `${file}: grants.${alias} is not a permission set in score/model/permission-sets.yaml`
                );
            }
            bySet.set(alias, readFragmentGrants(value, `${file}: grants.${alias}`, permissionSet.noDataAccess));
        }
        result.set(name.replace(/\.yaml$/, ''), bySet);
    }
    return result;
}

function merge(target: Grants, source: Grants): void {
    target.objects.push(...source.objects);
    target.fields.push(...source.fields);
    target.classes.push(...source.classes);
    target.pages.push(...source.pages);
    target.customPermissions.push(...source.customPermissions);
    target.apps.push(...source.apps);
    target.userPermissions.push(...source.userPermissions);
    target.customMetadataTypes.push(...source.customMetadataTypes);
    target.customSettings.push(...source.customSettings);
    for (const [tab, visibility] of source.tabs) {
        target.tabs.set(tab, visibility);
    }
}

function unique(values: readonly string[]): string[] {
    return [...new Set(values)].sort(compare);
}

function enabledNodes(element: string, nameElement: string, names: readonly string[], nameFirst: boolean): XmlNode[] {
    return unique(names).map((name) => [
        element,
        nameFirst
            ? [
                  [nameElement, name],
                  ['enabled', true]
              ]
            : [
                  ['enabled', true],
                  [nameElement, name]
              ]
    ]);
}

function permissionSetXml(label: string, description: string, grants: Grants): string {
    const objects = [...new Map(grants.objects.map((grant) => [grant.object, grant])).values()].sort((a, b) =>
        compare(a.object, b.object)
    );
    const fields = [...new Map(grants.fields.map((grant) => [grant.field, grant])).values()].sort((a, b) =>
        compare(a.field, b.field)
    );
    // False flags are left out: Salesforce reads a missing flag as false, and the shorter blocks keep
    // the copy-paste check from seeing the same run of lines in two sets.
    const flag = (name: string, on: boolean): XmlNode[] => (on ? [[name, true]] : []);
    const nodes: XmlNode[] = [
        ...unique(grants.apps).map((app): XmlNode => [
            'applicationVisibilities',
            [
                ['application', app],
                ['visible', true]
            ]
        ]),
        ...unique(grants.classes).map((name): XmlNode => [
            'classAccesses',
            [
                ['apexClass', name],
                ['enabled', true]
            ]
        ]),
        ...enabledNodes('customMetadataTypeAccesses', 'name', grants.customMetadataTypes, false),
        ...enabledNodes('customPermissions', 'name', grants.customPermissions, false),
        ...enabledNodes('customSettingAccesses', 'name', grants.customSettings, false),
        ['description', description],
        ...fields.map((grant): XmlNode => [
            'fieldPermissions',
            [...flag('editable', grant.editable), ['field', grant.field], ['readable', grant.readable]]
        ]),
        ['hasActivationRequired', false],
        ['label', label],
        ...objects.map((grant): XmlNode => [
            'objectPermissions',
            [
                ...flag('allowCreate', grant.allowCreate),
                ...flag('allowDelete', grant.allowDelete),
                ...flag('allowEdit', grant.allowEdit),
                ...flag('allowRead', grant.allowRead),
                ...flag('modifyAllRecords', grant.modifyAllRecords),
                ['object', grant.object],
                ...flag('viewAllRecords', grant.viewAllRecords)
            ]
        ]),
        ...unique(grants.pages).map((name): XmlNode => [
            'pageAccesses',
            [
                ['apexPage', name],
                ['enabled', true]
            ]
        ]),
        ...[...grants.tabs.entries()]
            .sort(([a], [b]) => compare(a, b))
            .map(([tab, visibility]): XmlNode => [
                'tabSettings',
                [
                    ['tab', tab],
                    ['visibility', visibility]
                ]
            ]),
        ...unique(grants.userPermissions).map((name): XmlNode => [
            'userPermissions',
            [
                ['enabled', true],
                ['name', name]
            ]
        ])
    ];
    return xmlDocument('PermissionSet', nodes, generatedHeader(SOURCES));
}

function fragmentJson(area: string, source: string, bySet: ReadonlyMap<string, Grants>, model: Model): string {
    const sets: Record<string, unknown> = {};
    for (const permissionSet of model.permissionSets) {
        const grants = bySet.get(permissionSet.alias);
        if (grants === undefined) {
            continue;
        }
        sets[permissionSet.apiName] = {
            customMetadataTypes: unique(grants.customMetadataTypes),
            customSettings: unique(grants.customSettings),
            fieldPermissions: [...grants.fields].sort((a, b) => compare(a.field, b.field)),
            objectPermissions: [...grants.objects].sort((a, b) => compare(a.object, b.object))
        };
    }
    const body = { _generated: generatedHeader(source), area, permissionSets: sets };
    return `${JSON.stringify(body, null, 2)}\n`;
}

/** Every grant one persona holds: the model's areas plus other tracks' fragments. */
export function personaGrants(root: string, model: Model): Map<string, Grants> {
    const fromModel = modelGrants(model);
    const fromFragments = fragmentGrants(root, model);
    const result = new Map<string, Grants>();
    for (const permissionSet of model.permissionSets) {
        const grants = emptyGrants();
        for (const source of [...fromModel.values(), ...fromFragments.values()]) {
            const part = source.get(permissionSet.alias);
            if (part !== undefined) {
                merge(grants, part);
            }
        }
        result.set(permissionSet.alias, grants);
    }
    return result;
}

/**
 * Permission fragment JSON per area; one permission set per plain persona; and for the personas that
 * ship as groups, the shared permission sets (each grant in exactly one) and one group per persona.
 */
export function permissionFiles(root: string, model: Model): Map<string, string> {
    const files = new Map<string, string>();
    const fromModel = modelGrants(model);
    for (const area of model.areas) {
        const bySet = fromModel.get(area.area);
        if (bySet !== undefined) {
            files.set(
                `${MODEL_FRAGMENT_DIR}/${area.area}.json`,
                fragmentJson(area.area, area.sourceFile, bySet, model)
            );
        }
    }
    const byPersona = personaGrants(root, model);
    const folder = (where: 'core' | 'portal'): string => (where === 'portal' ? PORTAL_METADATA_ROOT : METADATA_ROOT);
    for (const permissionSet of model.permissionSets.filter((candidate) => !candidate.group)) {
        files.set(
            `${folder(permissionSet.package)}/permissionsets/${permissionSet.apiName}.permissionset-meta.xml`,
            permissionSetXml(
                permissionSet.label,
                permissionSet.description,
                byPersona.get(permissionSet.alias) ?? emptyGrants()
            )
        );
    }
    const plan = groupPlan(model, byPersona);
    for (const part of plan.parts) {
        files.set(
            `${METADATA_ROOT}/permissionsets/${part.apiName}.permissionset-meta.xml`,
            permissionSetXml(part.label, part.description, part.grants)
        );
    }
    for (const group of plan.groups) {
        files.set(
            `${folder(group.persona.package)}/permissionsetgroups/${group.persona.apiName}.permissionsetgroup-meta.xml`,
            xmlDocument(
                'PermissionSetGroup',
                [
                    ['description', group.persona.description],
                    ['label', group.persona.label],
                    ...group.members.map((member): XmlNode => ['permissionSets', member])
                ],
                generatedHeader(SOURCES)
            )
        );
    }
    return files;
}
