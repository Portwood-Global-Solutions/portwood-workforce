// Unit tests for the regression personas (PLT-012), against a fake Salesforce CLI.
// Run with: node --test tests/regression/lib/personas.test.ts

import assert from 'node:assert/strict';
import { test } from 'node:test';
import type { SfResult } from '../../../scripts/lib/common.ts';
import {
    DEFAULT_PERSONAS,
    PERSONAS,
    describeResult,
    ensurePersonas,
    persona,
    personaAlias,
    scrub
} from './personas.ts';

const ORG_ID = '00D000000000001AAA';
const GROUPS = [
    'PW_Admin',
    'PW_Coordinator',
    'PW_Safety_Officer',
    'PW_Event_Staff',
    'PW_Shift_Lead',
    'PW_Chapter_Coordinator'
];

interface Assignment {
    Id: string;
    AssigneeId: string;
    PermissionSetGroupId: string | null;
    PermissionSet: { Name: string; IsOwnedByProfile: boolean };
}

/** A fake org behind a fake `sf`: users, aliases, and assignments, and a log of the commands run. */
function fakeOrg(seats = 100) {
    const users: Array<{ Id: string; Username: string; IsActive: boolean }> = [];
    const aliases = new Map<string, string>();
    const assignments: Assignment[] = [];
    const commands: string[][] = [];
    let next = 1;
    const id = (prefix: string) => `${prefix}${String(next++).padStart(12, '0')}AAA`;
    const groupId = (name: string) => `0PG${String(GROUPS.indexOf(name)).padStart(12, '0')}AAA`;
    const value = (args: string[], name: string) =>
        args.find((arg) => arg.startsWith(`${name}=`))?.slice(name.length + 1) ?? '';
    const ok = <T>(result: T): SfResult<T> => ({ status: 0, result, message: '' });

    const sf = <T>(args: string[]): SfResult<T> => {
        commands.push(args);
        const [a, b] = args;
        if (a === 'org' && b === 'display') {
            return ok({ id: ORG_ID }) as SfResult<T>;
        }
        if (a === 'alias' && b === 'list') {
            return ok([...aliases].map(([alias, username]) => ({ alias, value: username }))) as SfResult<T>;
        }
        const full = () => users.filter((user) => user.IsActive).length >= seats;
        const noLicense = { status: 1, result: undefined, message: 'LICENSE_LIMIT_EXCEEDED: License Limit Exceeded' };
        if (a === 'org' && b === 'create') {
            if (full()) {
                return noLicense;
            }
            const username = value(args, 'username');
            users.push({ Id: id('005'), Username: username, IsActive: true });
            aliases.set(args[args.indexOf('--set-alias') + 1], username);
            return ok({}) as SfResult<T>;
        }
        if (a === 'data' && b === 'query') {
            const soql = args[args.indexOf('--query') + 1];
            if (soql.includes('FROM User')) {
                return ok({ records: users.filter((user) => soql.includes(`'${user.Username}'`)) }) as SfResult<T>;
            }
            if (soql.includes('FROM PermissionSetGroup')) {
                return ok({
                    records: GROUPS.map((name) => ({ Id: groupId(name), DeveloperName: name, Status: 'Updated' }))
                }) as SfResult<T>;
            }
            if (soql.includes('FROM PermissionSetAssignment')) {
                return ok({
                    records: assignments.filter((row) => soql.includes(`'${row.AssigneeId}'`))
                }) as SfResult<T>;
            }
        }
        if (a === 'data' && b === 'create') {
            const values = args[args.indexOf('--values') + 1];
            const [, assignee, group] = /AssigneeId=(\S+) PermissionSetGroupId=(\S+)/.exec(values) ?? [];
            assignments.push({
                Id: id('0Pa'),
                AssigneeId: assignee,
                PermissionSetGroupId: group,
                PermissionSet: { Name: 'X', IsOwnedByProfile: false }
            });
            return ok({}) as SfResult<T>;
        }
        if (a === 'data' && b === 'delete') {
            const target = args[args.indexOf('--record-id') + 1];
            assignments.splice(
                assignments.findIndex((row) => row.Id === target),
                1
            );
            return ok({}) as SfResult<T>;
        }
        if (a === 'data' && b === 'update') {
            if (/IsActive=true/.test(args[args.indexOf('--values') + 1]) && full()) {
                return noLicense;
            }
            const target = users.find((user) => user.Id === args[args.indexOf('--record-id') + 1]);
            const values = args[args.indexOf('--values') + 1];
            if (target) {
                target.Username = /Username=(\S+)/.exec(values)?.[1] ?? target.Username;
                target.IsActive = !/IsActive=false/.test(values);
            }
            return ok({}) as SfResult<T>;
        }
        return { status: 1, result: undefined, message: `unexpected ${args.join(' ')}` };
    };
    return { sf, users, aliases, assignments, commands, groupId };
}

const noWait = () => undefined;

test('each persona gets one active user and exactly its own Portwood group; a second run makes none', () => {
    const org = fakeOrg();
    const first = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    assert.equal(first.created.length, PERSONAS.length);
    assert.equal(org.users.length, PERSONAS.length);
    for (const user of first.users) {
        const held = org.assignments.filter((row) => row.AssigneeId === user.userId);
        const expected = persona(user.name).group;
        assert.deepEqual(
            held.map((row) => row.PermissionSetGroupId),
            expected ? [org.groupId(expected)] : [],
            user.name
        );
    }
    const second = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    assert.equal(second.created.length, 0);
    assert.equal(second.reused.length, PERSONAS.length);
    assert.equal(org.users.length, PERSONAS.length);
    assert.deepEqual(
        second.users.map((user) => user.userId),
        first.users.map((user) => user.userId)
    );
});

test('extra Portwood access is taken away, so each persona holds exactly its own group', () => {
    const org = fakeOrg();
    const first = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    const casey = first.users.find((user) => user.name === 'Casey Coordinator');
    assert.ok(casey);
    org.assignments.push(
        {
            Id: '0Pa000000000900AAA',
            AssigneeId: casey.userId,
            PermissionSetGroupId: org.groupId('PW_Admin'),
            PermissionSet: { Name: 'X', IsOwnedByProfile: false }
        },
        {
            Id: '0Pa000000000901AAA',
            AssigneeId: casey.userId,
            PermissionSetGroupId: null,
            PermissionSet: { Name: 'PW_Demographics', IsOwnedByProfile: false }
        }
    );
    const again = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    assert.deepEqual(again.regranted, ['Casey Coordinator']);
    assert.deepEqual(
        org.assignments.filter((row) => row.AssigneeId === casey.userId).map((row) => row.PermissionSetGroupId),
        [org.groupId('PW_Coordinator')]
    );
});

test('200 scripts sharing the personas make each user once', () => {
    const org = fakeOrg();
    for (let i = 0; i < 200; i += 1) {
        ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    }
    assert.equal(org.users.length, PERSONAS.length);
    assert.equal(org.commands.filter(([a, b]) => a === 'org' && b === 'create').length, PERSONAS.length);
});

test('a user whose sign-in this machine lacks is retired and replaced, keeping one active user', () => {
    const org = fakeOrg();
    ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    org.aliases.delete(personaAlias('pwv-test', 'Sam Safety'));
    const again = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait, now: () => 1 });
    assert.deepEqual(again.retired, ['Sam Safety']);
    assert.deepEqual(again.created, ['Sam Safety']);
    assert.equal(org.users.filter((user) => user.IsActive).length, PERSONAS.length);
});

test('an unknown persona fails with a plain message, before any request', () => {
    const org = fakeOrg();
    assert.throws(() => persona('Pat Nobody'), /"Pat Nobody" is not a regression persona\. Use one of: Adrian Admin/);
    assert.throws(() => personaAlias('pwv-test', 'Pat Nobody'), /not a regression persona/);
    assert.throws(() => ensurePersonas('pwv-test', { sf: org.sf, names: ['Pat Nobody'] }), /not a regression persona/);
    assert.equal(org.commands.length, 0);
});

test('no username, org Id, or user Id reaches the log line or an error', () => {
    const org = fakeOrg();
    const result = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait });
    const line = describeResult(result);
    assert.match(line, /^7 persona users ready, 7 made, 0 reused\.$/);
    for (const user of org.users) {
        assert.ok(!line.includes(user.Username));
    }
    const failing = <T>(args: string[]): SfResult<T> =>
        args[0] === 'org' && args[1] === 'display'
            ? { status: 0, result: { id: ORG_ID } as T, message: '' }
            : {
                  status: 1,
                  result: undefined,
                  message: `Duplicate username sam-safety.x@persona.example.org in ${ORG_ID} at https://x.my.salesforce.com`
              };
    assert.throws(
        () => ensurePersonas('pwv-test', { sf: failing, wait: noWait }),
        (error: Error) =>
            !error.message.includes('@') && !error.message.includes(ORG_ID) && !error.message.includes('https://')
    );
    assert.equal(scrub(`user 005000000000001AAA at a@b.org`), 'user <id> at <username>');
});

test('with 4 licenses, the default personas fit and another persona takes a spare one in turn', () => {
    const org = fakeOrg(4);
    const first = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait, names: DEFAULT_PERSONAS });
    assert.equal(first.created.length, 4);
    const lee = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait, names: ['Lee Lead'] });
    assert.deepEqual(lee.created, ['Lee Lead']);
    assert.deepEqual(lee.parked, ['Una Unlisted']);
    const una = ensurePersonas('pwv-test', { sf: org.sf, wait: noWait, names: ['Una Unlisted', 'Sam Safety'] });
    assert.deepEqual(una.reused.sort(), ['Sam Safety', 'Una Unlisted']);
    assert.deepEqual(una.parked, ['Lee Lead']);
    assert.equal(org.users.filter((user) => user.IsActive).length, 4);
    assert.throws(
        () => ensurePersonas('pwv-test', { sf: org.sf, wait: noWait, names: PERSONAS.map((p) => p.name) }),
        /no Salesforce license is free, and every persona that has one is needed/
    );
});
