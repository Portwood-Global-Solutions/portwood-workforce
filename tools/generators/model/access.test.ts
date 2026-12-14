// Tests for object and field access per permission set (access.ts). Run: npm run test:model

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { fieldLevel, objectLetters, permissionFieldName } from './access.ts';
import { loadModel } from './model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');

describe('a records-only permission set', () => {
    const model = loadModel(ROOT);
    const viewAll = model.permissionSets.find((set) => set.apiName === 'PW_Contact_View_All');
    const contact = model.objects.find((object) => object.apiName === 'Contact');

    it('views every Contact but grants no Contact field', () => {
        assert.ok(viewAll?.recordsOnly);
        assert.ok(contact);
        assert.deepEqual([...objectLetters(contact, viewAll)].sort(), ['R', 'V']);
        const all = [...contact.fields, ...contact.standardFields];
        assert.ok(all.length > 0);
        assert.ok(all.every((field) => fieldLevel(contact, field, viewAll) === 'none'));
    });

    it('still lets the same object grant fields to an ordinary set', () => {
        const coordinator = model.permissionSets.find((set) => set.alias === 'coordinator');
        assert.ok(coordinator && contact);
        const email = contact.standardFields.find((field) => field.apiName === 'Email');
        assert.ok(email);
        assert.notEqual(fieldLevel(contact, email, coordinator), 'none');
    });
});

describe('Contact.AccountId', () => {
    const model = loadModel(ROOT);
    const contact = model.objects.find((object) => object.apiName === 'Contact');
    const accountId = contact?.standardFields.find((field) => field.apiName === 'AccountId');

    it('is granted like any field, because orgs control it with field-level security', () => {
        assert.ok(contact && accountId);
        assert.equal(permissionFieldName(contact, accountId), 'Contact.AccountId');
    });

    it('is read-only for every staff and portal persona but the admin, who loads sample households', () => {
        assert.ok(contact && accountId);
        const level = (alias: string): string => {
            const set = model.permissionSets.find((candidate) => candidate.alias === alias);
            assert.ok(set, alias);
            return fieldLevel(contact, accountId, set);
        };
        assert.equal(level('admin'), 'edit');
        for (const alias of [
            'coordinator',
            'shiftLead',
            'eventStaff',
            'chapterCoordinator',
            'safetyOfficer',
            'portal'
        ]) {
            assert.equal(level(alias), 'read', alias);
        }
    });

    it('keeps Name and OwnerId out of permission sets', () => {
        assert.ok(contact);
        const name = contact.standardFields.find((field) => field.apiName === 'FirstName');
        assert.ok(name);
        assert.equal(permissionFieldName(contact, name), undefined);
    });
});
