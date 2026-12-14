// Staff personas for the regression scripts (PLT-012).
//
// The acceptance scenarios start with named staff users: "Casey Coordinator" with the Portwood
// Coordinator permission set group, "Sam Safety" with the Safety Officer group, and so on. The runner
// (npm run regression) calls ensurePersonas once per run, which makes one active Standard user per
// persona in the org, gives each exactly its own Portwood permission set group, and reuses them on
// later runs. A script then acts as one through the asPersona fixture (fixtures.ts).
//
// Sign-in goes through the Salesforce CLI: `sf org create user` keeps the new user's auth in the
// CLI's own store under an alias (<org alias>-persona-<key>), so a script opens frontdoor or an API
// session for that alias and never handles a password. The users have no password at all.
//
// Usernames are <key>.<org Id>@persona.example.org and emails <key>@persona.example.org: a reserved
// domain, never a real person. No username, session, or org Id is printed, logged, or written to a
// file by this module; its messages name personas and aliases only.

import { sf as runSf, type SfResult } from '../../../scripts/lib/common.ts';

export interface Persona {
    /** The name the acceptance scenarios use, such as "Casey Coordinator". */
    readonly name: string;
    /** A short, lower-case key used in the CLI alias and the username. */
    readonly key: string;
    /** The Portwood permission set group the persona holds, or null for none. */
    readonly group: string | null;
}

/** Every persona a scenario may name. A scenario's other staff names are not personas. */
export const PERSONAS: readonly Persona[] = [
    { name: 'Adrian Admin', key: 'adrian-admin', group: 'PW_Admin' },
    { name: 'Casey Coordinator', key: 'casey-coordinator', group: 'PW_Coordinator' },
    { name: 'Sam Safety', key: 'sam-safety', group: 'PW_Safety_Officer' },
    { name: 'Erin Events', key: 'erin-events', group: 'PW_Event_Staff' },
    { name: 'Lee Lead', key: 'lee-lead', group: 'PW_Shift_Lead' },
    { name: 'Chris Chapter', key: 'chris-chapter', group: 'PW_Chapter_Coordinator' },
    { name: 'Una Unlisted', key: 'una-unlisted', group: null }
];

/** Marks the users this module made (User.Department), so they can be told apart from real ones. */
export const PERSONA_DEPARTMENT = 'Portwood regression persona';
/** The reserved domain for persona usernames and emails. */
export const PERSONA_DOMAIN = 'persona.example.org';
/** Every persona is a Standard User, on a Salesforce license. */
export const PERSONA_PROFILE = 'Standard User';
/**
 * The personas the runner makes before the scripts run. An Enterprise scratch org has 5 Salesforce
 * licenses and the admin holds one, so the other personas are made when a script first asks for
 * them, turning off a persona no script in this run needs (SEAT_ORDER) when no license is free.
 */
export const DEFAULT_PERSONAS = ['Adrian Admin', 'Casey Coordinator', 'Sam Safety', 'Una Unlisted'];
/** Which persona gives up its license first when another needs one. */
export const SEAT_ORDER = [
    'Chris Chapter',
    'Lee Lead',
    'Erin Events',
    'Una Unlisted',
    'Sam Safety',
    'Adrian Admin',
    'Casey Coordinator'
];
const LICENSE_FULL = /LICENSE_LIMIT_EXCEEDED|license/i;

const ALIAS = /^[A-Za-z0-9._-]+$/;
const ID = /^[a-zA-Z0-9]{15}(?:[a-zA-Z0-9]{3})?$/;
const GROUP_READY_TRIES = 30;

/** The persona with this name. Fails with a plain message, before any request, for an unknown name. */
export function persona(name: string): Persona {
    const found = PERSONAS.find((item) => item.name === name);
    if (!found) {
        throw new Error(
            `"${name}" is not a regression persona. Use one of: ${PERSONAS.map((p) => p.name).join(', ')}.`
        );
    }
    return found;
}

/** The Salesforce CLI alias that holds a persona's sign-in for an org alias. Not secret. */
export function personaAlias(orgAlias: string, name: string): string {
    if (!ALIAS.test(orgAlias)) {
        throw new Error(`"${orgAlias}" is not an org alias.`);
    }
    return `${orgAlias}-persona-${persona(name).key}`;
}

/** A persona's username in one org: unique across Salesforce, on the reserved domain. */
export function personaUsername(item: Persona, orgId: string): string {
    if (!ID.test(orgId)) {
        throw new Error('The org Id is not a Salesforce Id.');
    }
    return `${item.key}.${orgId.toLowerCase()}@${PERSONA_DOMAIN}`;
}

/** Takes usernames, addresses, and Ids out of a CLI message before it is shown. */
export function scrub(text: string): string {
    return text
        .replace(/https?:\/\/\S+/g, '<address>')
        .replace(/[^\s"'<>]+@[^\s"'<>]+/g, '<username>')
        .replace(/\b(00D|005)[a-zA-Z0-9]{12}(?:[a-zA-Z0-9]{3})?\b/g, '<id>')
        .slice(0, 400);
}

/** Runs one sf command with --json and returns its answer. Swappable in unit tests. */
export type SfRunner = <T>(args: string[]) => SfResult<T>;

export interface PersonaUser {
    readonly name: string;
    readonly alias: string;
    readonly userId: string;
    readonly group: string | null;
}

export interface EnsureResult {
    readonly users: PersonaUser[];
    readonly created: string[];
    readonly reused: string[];
    readonly retired: string[];
    readonly regranted: string[];
    /** Personas turned off to free a license for another. */
    readonly parked: string[];
}

interface UserRow {
    Id: string;
    Username: string;
    IsActive: boolean;
}

interface AssignmentRow {
    Id: string;
    AssigneeId: string;
    PermissionSetGroupId: string | null;
    PermissionSet?: { Name?: string; IsOwnedByProfile?: boolean } | null;
}

function quote(value: string): string {
    return `'${value.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
}

function sleep(ms: number): void {
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

class Org {
    readonly alias: string;
    private readonly sf: SfRunner;

    constructor(alias: string, sf: SfRunner) {
        this.alias = alias;
        this.sf = sf;
    }

    attempt<T>(args: string[]): SfResult<T> {
        return this.sf<T>([...args, '--target-org', this.alias]);
    }

    run<T>(args: string[], what: string): T {
        const answer = this.attempt<T>(args);
        if (answer.status !== 0 || answer.result === undefined) {
            throw new Error(`${what} in ${this.alias} failed: ${scrub(answer.message)}`);
        }
        return answer.result;
    }

    query<T>(soql: string, what: string): T[] {
        return this.run<{ records?: T[] }>(['data', 'query', '--query', soql], what).records ?? [];
    }

    create(sobject: string, values: string, what: string): void {
        this.run(['data', 'create', 'record', '--sobject', sobject, '--values', values], what);
    }

    update(sobject: string, id: string, values: string, what: string): void {
        this.run(['data', 'update', 'record', '--sobject', sobject, '--record-id', id, '--values', values], what);
    }

    remove(sobject: string, id: string, what: string): void {
        this.run(['data', 'delete', 'record', '--sobject', sobject, '--record-id', id], what);
    }
}

/** The CLI aliases and the usernames they point at. Kept in memory only. */
function aliases(sf: SfRunner): Map<string, string> {
    const answer = sf<Array<{ alias?: string; value?: string }>>(['alias', 'list']);
    return new Map((answer.result ?? []).map((row) => [row.alias ?? '', row.value ?? '']));
}

/** Waits until the persona groups have finished recalculating; a group is assignable only then. */
function readyGroups(org: Org, names: string[], wait: (ms: number) => void): Map<string, string> {
    if (names.length === 0) {
        return new Map();
    }
    for (let attempt = 1; attempt <= GROUP_READY_TRIES; attempt += 1) {
        const groups = org.query<{ Id: string; DeveloperName: string; Status: string }>(
            `SELECT Id, DeveloperName, Status FROM PermissionSetGroup WHERE DeveloperName IN (${names.map(quote).join(',')})`,
            'Reading the Portwood permission set groups'
        );
        const missing = names.filter((name) => !groups.some((group) => group.DeveloperName === name));
        if (missing.length > 0) {
            throw new Error(`${missing.join(', ')} is not in ${org.alias}. Deploy force-app/core first.`);
        }
        if (groups.every((group) => group.Status === 'Updated')) {
            return new Map(groups.map((group) => [group.DeveloperName, group.Id]));
        }
        wait(10_000);
    }
    throw new Error(`The permission set groups in ${org.alias} did not finish recalculating.`);
}

function createUserArgs(item: Persona, username: string, alias: string): string[] {
    const [firstName, ...rest] = item.name.split(' ');
    return [
        'org',
        'create',
        'user',
        '--set-alias',
        alias,
        `username=${username}`,
        `email=${item.key}@${PERSONA_DOMAIN}`,
        `firstName=${firstName}`,
        `lastName=${rest.join(' ')}`,
        `profileName=${PERSONA_PROFILE}`,
        `department=${PERSONA_DEPARTMENT}`
    ];
}

/**
 * Makes or reuses one active Standard user per persona in the org, each with exactly its own
 * Portwood permission set group, and a CLI alias holding its sign-in. Safe to run again: a persona
 * whose user and alias exist is reused. A user whose sign-in this machine does not hold (made on
 * another machine) is renamed, turned off, and replaced, so each persona keeps one active user.
 * @param orgAlias the org's CLI alias
 * @param options sf runner and wait, for unit tests; `names` limits the work to some personas
 */
export function ensurePersonas(
    orgAlias: string,
    options: { sf?: SfRunner; wait?: (ms: number) => void; names?: string[]; now?: () => number } = {}
): EnsureResult {
    const sf = options.sf ?? runSf;
    const wait = options.wait ?? sleep;
    const now = options.now ?? Date.now;
    const chosen = (options.names ?? PERSONAS.map((item) => item.name)).map(persona);
    const org = new Org(orgAlias, sf);
    const orgId = org.run<{ id?: string }>(['org', 'display'], 'Reading the org').id ?? '';
    const wanted = new Map(chosen.map((item) => [item.name, personaUsername(item, orgId)]));
    const result: EnsureResult = { users: [], created: [], reused: [], retired: [], regranted: [], parked: [] };
    const everyone = new Map(PERSONAS.map((item) => [personaUsername(item, orgId), item.name]));

    /** Runs a step that takes a license; when none is free, turns off a persona not asked for, and tries again. */
    const withSeat = (args: string[], what: string): void => {
        let answer = org.attempt(args);
        while (answer.status !== 0 && LICENSE_FULL.test(answer.message)) {
            const active = org.query<UserRow>(
                `SELECT Id, Username, IsActive FROM User WHERE IsActive = true AND Username IN (${[...everyone.keys()].map(quote).join(',')})`,
                'Reading the active persona users'
            );
            const spare = SEAT_ORDER.filter((name) => !chosen.some((item) => item.name === name))
                .map((name) => active.find((user) => everyone.get(user.Username) === name))
                .find((user): user is UserRow => user !== undefined);
            if (!spare) {
                throw new Error(
                    `${what} in ${orgAlias} failed: no Salesforce license is free, and every persona that has one is needed.`
                );
            }
            const name = everyone.get(spare.Username) as string;
            org.update('User', spare.Id, 'IsActive=false', `Turning off "${name}" to free a license`);
            result.parked.push(name);
            answer = org.attempt(args);
        }
        if (answer.status !== 0) {
            throw new Error(`${what} in ${orgAlias} failed: ${scrub(answer.message)}`);
        }
    };

    const existing = () =>
        org.query<UserRow>(
            `SELECT Id, Username, IsActive FROM User WHERE Username IN (${[...wanted.values()].map(quote).join(',')})`,
            'Reading the persona users'
        );
    const known = aliases(sf);
    for (const user of existing()) {
        const item = chosen.find((candidate) => wanted.get(candidate.name) === user.Username);
        if (!item) {
            continue;
        }
        const alias = personaAlias(orgAlias, item.name);
        if (known.get(alias) === user.Username) {
            if (!user.IsActive) {
                withSeat(
                    [
                        'data',
                        'update',
                        'record',
                        '--sobject',
                        'User',
                        '--record-id',
                        user.Id,
                        '--values',
                        'IsActive=true'
                    ],
                    `Turning on "${item.name}"`
                );
            }
            result.reused.push(item.name);
            continue;
        }
        // This machine holds no sign-in for the user, so it cannot act as it. Rename it out of the way.
        const retiredName = `r${now().toString(36)}.${user.Username}`.slice(0, 80);
        org.update('User', user.Id, `Username=${retiredName} IsActive=false`, `Retiring the old "${item.name}"`);
        result.retired.push(item.name);
    }
    for (const item of chosen) {
        if (result.reused.includes(item.name)) {
            continue;
        }
        withSeat(
            createUserArgs(item, wanted.get(item.name) as string, personaAlias(orgAlias, item.name)),
            `Making the persona user "${item.name}"`
        );
        result.created.push(item.name);
    }

    const users = existing();
    const idOf = (item: Persona): string => {
        const user = users.find((row) => row.Username === wanted.get(item.name));
        if (!user) {
            throw new Error(`The persona user "${item.name}" is not in ${orgAlias} after it was made.`);
        }
        return user.Id;
    };
    const groupNames = [...new Set(chosen.map((item) => item.group).filter((name): name is string => !!name))];
    const groups = readyGroups(org, groupNames, wait);
    const ids = chosen.map(idOf);
    const assignments = org.query<AssignmentRow>(
        'SELECT Id, AssigneeId, PermissionSetGroupId, PermissionSet.Name, PermissionSet.IsOwnedByProfile ' +
            `FROM PermissionSetAssignment WHERE AssigneeId IN (${ids.map(quote).join(',')})`,
        'Reading the persona permission set assignments'
    );
    for (const item of chosen) {
        const userId = idOf(item);
        const groupId = item.group ? groups.get(item.group) : undefined;
        const mine = assignments.filter((row) => row.AssigneeId === userId);
        let changed = false;
        for (const row of mine) {
            const otherGroup = row.PermissionSetGroupId !== null && row.PermissionSetGroupId !== groupId;
            const portwoodSet =
                row.PermissionSetGroupId === null &&
                row.PermissionSet?.IsOwnedByProfile !== true &&
                (row.PermissionSet?.Name ?? '').startsWith('PW_');
            if (otherGroup || portwoodSet) {
                org.remove('PermissionSetAssignment', row.Id, `Taking extra access from "${item.name}"`);
                changed = true;
            }
        }
        if (groupId && !mine.some((row) => row.PermissionSetGroupId === groupId)) {
            org.create(
                'PermissionSetAssignment',
                `AssigneeId=${userId} PermissionSetGroupId=${groupId}`,
                `Giving "${item.name}" the ${item.group} permission set group`
            );
            changed = true;
        }
        if (changed && !result.created.includes(item.name)) {
            result.regranted.push(item.name);
        }
        result.users.push({ name: item.name, alias: personaAlias(orgAlias, item.name), userId, group: item.group });
    }
    return result;
}

/** One line for the runner's log: counts and names, no usernames. */
export function describeResult(result: EnsureResult): string {
    const parts = [`${result.users.length} persona users ready`, `${result.created.length} made`];
    parts.push(`${result.reused.length} reused`);
    if (result.retired.length > 0) {
        parts.push(`${result.retired.length} replaced (${result.retired.join(', ')})`);
    }
    if (result.parked.length > 0) {
        parts.push(`turned off to free a license: ${result.parked.join(', ')}`);
    }
    if (result.regranted.length > 0) {
        parts.push(`access reset for ${result.regranted.join(', ')}`);
    }
    return `${parts.join(', ')}.`;
}

/** Whether this machine's CLI holds a sign-in alias for the persona in the org. */
export function personaKnown(orgAlias: string, name: string, sf: SfRunner = runSf): boolean {
    return (aliases(sf).get(personaAlias(orgAlias, name)) ?? '') !== '';
}
