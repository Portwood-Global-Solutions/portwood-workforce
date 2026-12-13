// Splits the access of the personas that ship as permission set groups into small shared permission
// sets: each grant goes to the one set named for exactly the personas that hold it. Each persona's
// group then lists the sets it needs. A grant several personas share is written once, so Code
// Analyzer's copy-paste check finds no repeated runs of grants across the sets.
//
// The plan also checks itself: every persona's group must add up to exactly the persona's access
// (the access the score gives it), and no two groups may list three or more members in the same
// order (the copy-paste check would read a long shared run of member lines as a copy).
import type { FieldGrant, Grants, ObjectGrant } from './permissions.ts';
import type { Model, ObjectDef, PermissionSetDef } from './model.ts';
import { ScoreError, compare, masterDetailFields } from './model.ts';

/** One shared permission set inside the groups. */
export interface GroupPart {
    readonly apiName: string;
    readonly label: string;
    readonly description: string;
    /** The aliases of the personas whose groups include this set. */
    readonly personas: readonly string[];
    readonly grants: Grants;
}

/** One permission set group: a persona and its member permission sets, in file order. */
export interface GroupDef {
    readonly persona: PermissionSetDef;
    readonly members: readonly string[];
}

export interface GroupPlan {
    readonly parts: readonly GroupPart[];
    readonly groups: readonly GroupDef[];
}

/** The longest run of members two groups may list in the same order. */
const MAX_SHARED_RUN = 2;
const LETTERS = ['C', 'R', 'E', 'D', 'V', 'M'] as const;
type Letter = (typeof LETTERS)[number];
/** What each object letter needs in the same permission set. */
const NEEDS: Readonly<Record<Letter, readonly Letter[]>> = {
    C: ['R'],
    R: [],
    E: ['R'],
    D: ['R', 'E'],
    V: ['R'],
    M: ['R', 'E', 'D', 'V']
};

/** One grant as a string key: `o|Object|R`, `f|Object.Field|e`, `c|ClassName`, and so on. */
export function atomsOf(grants: Grants): Set<string> {
    const atoms = new Set<string>();
    for (const grant of grants.objects) {
        const flags: Record<Letter, boolean> = {
            C: grant.allowCreate,
            R: grant.allowRead,
            E: grant.allowEdit,
            D: grant.allowDelete,
            V: grant.viewAllRecords,
            M: grant.modifyAllRecords
        };
        for (const letter of LETTERS) {
            if (flags[letter]) {
                atoms.add(`o|${grant.object}|${letter}`);
            }
        }
    }
    for (const grant of grants.fields) {
        if (grant.readable) {
            atoms.add(`f|${grant.field}|r`);
        }
        if (grant.editable) {
            atoms.add(`f|${grant.field}|e`);
        }
    }
    const lists: [string, readonly string[]][] = [
        ['c', grants.classes],
        ['p', grants.pages],
        ['x', grants.customPermissions],
        ['a', grants.apps],
        ['u', grants.userPermissions],
        ['m', grants.customMetadataTypes],
        ['s', grants.customSettings]
    ];
    for (const [kind, names] of lists) {
        for (const name of names) {
            atoms.add(`${kind}|${name}`);
        }
    }
    for (const [tab, visibility] of grants.tabs) {
        atoms.add(`t|${tab}|${visibility}`);
    }
    return atoms;
}

function blankGrants(): Grants {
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

/** Turns grant keys back into grants. */
export function grantsOf(atoms: ReadonlySet<string>): Grants {
    const grants = blankGrants();
    const objects = new Map<string, Set<string>>();
    const fields = new Map<string, Set<string>>();
    for (const atom of atoms) {
        const [kind = '', name = '', extra = ''] = atom.split('|');
        switch (kind) {
            case 'o':
                objects.set(name, (objects.get(name) ?? new Set<string>()).add(extra));
                break;
            case 'f':
                fields.set(name, (fields.get(name) ?? new Set<string>()).add(extra));
                break;
            case 'c':
                grants.classes.push(name);
                break;
            case 'p':
                grants.pages.push(name);
                break;
            case 'x':
                grants.customPermissions.push(name);
                break;
            case 'a':
                grants.apps.push(name);
                break;
            case 'u':
                grants.userPermissions.push(name);
                break;
            case 'm':
                grants.customMetadataTypes.push(name);
                break;
            case 's':
                grants.customSettings.push(name);
                break;
            case 't':
                grants.tabs.set(name, extra);
                break;
            default:
                throw new ScoreError(`unknown grant ${atom}`);
        }
    }
    for (const [object, letters] of objects) {
        const grant: ObjectGrant = {
            object,
            allowCreate: letters.has('C'),
            allowRead: letters.has('R'),
            allowEdit: letters.has('E'),
            allowDelete: letters.has('D'),
            viewAllRecords: letters.has('V'),
            modifyAllRecords: letters.has('M')
        };
        grants.objects.push(grant);
    }
    for (const [field, levels] of fields) {
        const grant: FieldGrant = { field, readable: levels.has('r') || levels.has('e'), editable: levels.has('e') };
        grants.fields.push(grant);
    }
    return grants;
}

/** The grants a set needs alongside its own so Salesforce accepts it (Edit needs Read, and so on). */
function needed(atoms: ReadonlySet<string>, model: Model): Set<string> {
    const result = new Set<string>();
    for (const atom of atoms) {
        const [kind = '', name = '', extra = ''] = atom.split('|');
        if (kind === 'f' && extra === 'e') {
            result.add(`f|${name}|r`);
        }
        if (kind !== 'o') {
            continue;
        }
        for (const letter of NEEDS[extra as Letter]) {
            result.add(`o|${name}|${letter}`);
        }
        const object: ObjectDef | undefined = model.byName.get(name);
        for (const field of object === undefined ? [] : masterDetailFields(object)) {
            if (field.referenceTo !== undefined) {
                result.add(`o|${field.referenceTo}|R`);
            }
        }
        // Salesforce ties Contact and Account reads together both ways within one permission set.
        if (name === 'Contact') {
            result.add('o|Account|R');
        }
        if (name === 'Account') {
            result.add('o|Contact|R');
        }
    }
    return result;
}

function partName(personas: readonly PermissionSetDef[], groups: readonly PermissionSetDef[]): string {
    const staff = groups.filter((persona) => persona.package === 'core');
    if (personas.length === groups.length) {
        return 'PW_Grants_All';
    }
    if (personas.length === staff.length && personas.every((persona) => persona.package === 'core')) {
        return 'PW_Grants_All_Staff';
    }
    return `PW_Grants_${personas.map((persona) => persona.short).join('_')}`;
}

function partDescription(personas: readonly PermissionSetDef[], groups: readonly PermissionSetDef[]): string {
    const who =
        personas.length === groups.length
            ? 'every Portwood persona'
            : personas.map((persona) => persona.label.replace(/^Portwood /, '')).join(', ');
    return `Grants shared by ${who}. Part of their permission set groups; assign a group, not this set.`;
}

function partLabel(personas: readonly PermissionSetDef[], apiName: string): string {
    if (apiName === 'PW_Grants_All') {
        return 'Portwood Grants: Everyone';
    }
    if (apiName === 'PW_Grants_All_Staff') {
        return 'Portwood Grants: All Staff';
    }
    const words = personas.map((persona) => persona.label.replace(/^Portwood /, ''));
    const long = `Portwood Grants: ${words.join(', ')}`;
    return long.length <= 80 ? long : `Portwood Grants: ${personas.map((persona) => persona.short).join(', ')}`;
}

/** The longest run of members two lists share in the same order. */
export function longestSharedRun(a: readonly string[], b: readonly string[]): number {
    let best = 0;
    for (let i = 0; i < a.length; i += 1) {
        for (let j = 0; j < b.length; j += 1) {
            let length = 0;
            while (i + length < a.length && j + length < b.length && a[i + length] === b[j + length]) {
                length += 1;
            }
            best = Math.max(best, length);
        }
    }
    return best;
}

/**
 * Orders each group's members so that no pair of members sits next to each other, in the same
 * order, in two groups. Greedy and deterministic: groups in score order, members by name.
 */
function orderMembers(memberLists: readonly (readonly string[])[]): string[][] {
    const usedPairs = new Set<string>();
    return memberLists.map((members) => {
        const remaining = [...members].sort(compare);
        const order: string[] = [];
        let previous: string | undefined;
        while (remaining.length > 0) {
            const index = Math.max(
                0,
                remaining.findIndex((name) => previous === undefined || !usedPairs.has(`${previous}>${name}`))
            );
            const next = remaining.splice(index, 1)[0] ?? '';
            if (previous !== undefined) {
                usedPairs.add(`${previous}>${next}`);
            }
            order.push(next);
            previous = next;
        }
        return order;
    });
}

/** Splits the group personas' grants into shared sets and lists each group's members. */
export function groupPlan(model: Model, byPersona: ReadonlyMap<string, Grants>): GroupPlan {
    const groups = model.permissionSets.filter((persona) => persona.group);
    const plain = new Map(model.permissionSets.filter((persona) => !persona.group).map((p) => [p.alias, p]));
    const atomsByPersona = new Map<string, Set<string>>(
        groups.map((persona) => [persona.alias, atomsOf(byPersona.get(persona.alias) ?? blankGrants())])
    );
    const bySignature = new Map<string, Set<string>>();
    const allAtoms = new Set<string>([...atomsByPersona.values()].flatMap((atoms) => [...atoms]));
    for (const atom of [...allAtoms].sort(compare)) {
        const holders = groups.filter((persona) => atomsByPersona.get(persona.alias)?.has(atom) === true);
        const key = holders.map((persona) => persona.alias).join(',');
        bySignature.set(key, (bySignature.get(key) ?? new Set<string>()).add(atom));
    }
    const parts: GroupPart[] = [];
    const taken = new Set<string>(model.permissionSets.map((persona) => persona.apiName));
    const signatures = [...bySignature.keys()].sort(
        (a, b) => b.split(',').length - a.split(',').length || compare(a, b)
    );
    for (const signature of signatures) {
        const aliases = signature.split(',');
        const personas = groups.filter((persona) => aliases.includes(persona.alias));
        const own = bySignature.get(signature) ?? new Set<string>();
        const atoms = new Set<string>(own);
        // A needed grant joins the set only when every persona of the set holds it already, so a
        // set never gives a persona more than the score does. Repeat until nothing more is needed:
        // a detail object's master may itself be a detail (Registration, Event, Program).
        let added = true;
        while (added) {
            added = false;
            for (const extra of needed(atoms, model)) {
                if (
                    !atoms.has(extra) &&
                    personas.every((persona) => atomsByPersona.get(persona.alias)?.has(extra) === true)
                ) {
                    atoms.add(extra);
                    added = true;
                }
            }
        }
        const apiName = partName(personas, groups);
        if (taken.has(apiName) || apiName.length > 80) {
            throw new ScoreError(`permission set name ${apiName} is taken or longer than 80 characters`);
        }
        taken.add(apiName);
        if (partDescription(personas, groups).length > 255) {
            throw new ScoreError(`${apiName}: its description would be longer than 255 characters`);
        }
        parts.push({
            apiName,
            label: partLabel(personas, apiName),
            description: partDescription(personas, groups),
            personas: aliases,
            grants: grantsOf(atoms)
        });
    }
    const memberLists = groups.map((persona) => [
        ...parts.filter((part) => part.personas.includes(persona.alias)).map((part) => part.apiName),
        ...persona.includes.map((alias) => {
            const set = plain.get(alias);
            if (set === undefined) {
                throw new ScoreError(`${persona.alias}.includes: ${alias} is not a plain permission set`);
            }
            return set.apiName;
        })
    ]);
    const ordered = orderMembers(memberLists);
    const plan: GroupPlan = {
        parts,
        groups: groups.map((persona, index) => ({ persona, members: ordered[index] ?? [] }))
    };
    checkPlan(plan, atomsByPersona);
    return plan;
}

function checkPlan(plan: GroupPlan, atomsByPersona: ReadonlyMap<string, ReadonlySet<string>>): void {
    const partAtoms = new Map(plan.parts.map((part) => [part.apiName, atomsOf(part.grants)]));
    for (const group of plan.groups) {
        const expected = atomsByPersona.get(group.persona.alias) ?? new Set<string>();
        const actual = new Set<string>(group.members.flatMap((member) => [...(partAtoms.get(member) ?? [])]));
        const missing = [...expected].filter((atom) => !actual.has(atom));
        const extra = [...actual].filter((atom) => !expected.has(atom));
        if (missing.length > 0 || extra.length > 0) {
            throw new ScoreError(
                `${group.persona.apiName}: the group's sets do not add up to the persona's access ` +
                    `(missing ${missing.slice(0, 5).join(', ')}; extra ${extra.slice(0, 5).join(', ')})`
            );
        }
    }
    for (const [index, a] of plan.groups.entries()) {
        for (const b of plan.groups.slice(index + 1)) {
            const run = longestSharedRun(a.members, b.members);
            if (run > MAX_SHARED_RUN) {
                throw new ScoreError(
                    `${a.persona.apiName} and ${b.persona.apiName} list ${run} members in the same order; ` +
                        'the copy-paste check would flag it'
                );
            }
        }
    }
}
