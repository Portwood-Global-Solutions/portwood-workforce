// Tests for the generated test data factory's parents and guards (apex.ts). Run: npm run test:model

import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { apexFiles, guardedObjects, ownParentFields, presentGuards } from './apex.ts';
import type { Model, ObjectDef } from './model.ts';
import { loadModel } from './model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const ENGINE = 'force-app/core/main/default/classes/PW_TestDataFactoryEngine.cls';
const PEOPLE = 'force-app/core/main/default/classes/PW_TestDataFactoryPeople.cls';
const PROVIDERS = 'force-app/core/main/default/classes/PW_TestDataFactoryProviderSlots.cls';

/** The model with one object's sample.unique replaced, as a join object like Chapter Staff declares it. */
function withUnique(model: Model, apiName: string, unique: readonly string[]): Model {
    const swap = (object: ObjectDef): ObjectDef =>
        object.apiName === apiName ? { ...object, sampleUnique: unique } : object;
    return {
        ...model,
        objects: model.objects.map(swap),
        areas: model.areas.map((area) => ({ ...area, objects: area.objects.map(swap) }))
    };
}

describe('a join object whose unique pair is a parent and a shared value (A39)', () => {
    const model = loadModel(ROOT);
    const member = model.objects.find((object) => object.apiName === 'PW_Group_Member__c');
    const parents = new Set(['PW_Volunteer_Group__c', 'PW_Contact__c']);

    it('gives each record its own parent for the parent half of the pair', () => {
        assert.ok(member);
        const joined = { ...member, sampleUnique: ['PW_Volunteer_Group__c', 'PW_Member_Type__c'] };
        assert.deepEqual([...ownParentFields(joined, parents)], ['PW_Volunteer_Group__c']);
        const people = apexFiles(withUnique(model, 'PW_Group_Member__c', joined.sampleUnique)).get(PEOPLE) ?? '';
        assert.match(
            people,
            /\.byOwnParent\('PW_Volunteer_Group__c', 'PW_TestDataFactoryPeople\.VolunteerGroupBuilder'\)/
        );
        assert.match(people, /\.byParent\('PW_Contact__c',/);
    });

    it('keeps shared parents when both halves of the pair are parents', () => {
        assert.ok(member);
        assert.equal(ownParentFields(member, parents).size, 0);
        const people = apexFiles(model).get(PEOPLE) ?? '';
        assert.match(people, /\.byParent\('PW_Volunteer_Group__c',/);
        assert.doesNotMatch(people, /byOwnParent/);
    });

    it('makes one parent per record in the engine, for insertMany and saveRows', () => {
        const files = apexFiles(model);
        const engine = files.get(ENGINE) ?? '';
        const parentsHelper = files.get(ENGINE.replace('Engine.cls', 'Parents.cls')) ?? '';
        assert.match(engine, /public PW_TestDataFactoryEngine byOwnParent\(String field, String builderType\)/);
        assert.equal(
            engine.match(
                /PW_TestDataFactoryParents\.makeOwn\(PW_TestDataFactoryParents\.only\(parents, ownParents\), records, given\);/g
            )?.length,
            2
        );
        assert.match(parentsHelper, /parent\.engine\(\)\.insertRecords\(records\.size\(\)\)/);
        assert.doesNotMatch(parentsHelper, /Database\.insert|\binsert\s/, 'only the engine saves records');
    });
});

describe('objects with a Portwood guard (A40)', () => {
    const model = loadModel(ROOT);
    const guarded = guardedObjects(ROOT);
    const builder = (file: string, name: string): string => {
        const start = file.indexOf(`public class ${name} `);
        return start === -1 ? '' : file.slice(start, file.indexOf('\n    }\n', start));
    };

    it('reads the guards: entries of score/contracts', () => {
        assert.equal(guarded.get('PW_Background_Check__c'), 'PW_ProviderSlotsGuard');
        assert.equal(guarded.get('PW_Expense_Claim__c'), 'PW_ProviderSlotsGuard');
    });

    it('names a guard only once its class is in the repository', () => {
        const root = mkdtempSync(join(tmpdir(), 'pw-guards-'));
        try {
            assert.equal(presentGuards(root, guarded).size, 0);
            const classes = join(root, 'force-app/core/providers/classes');
            mkdirSync(classes, { recursive: true });
            writeFileSync(join(classes, 'PW_ProviderSlotsGuard.cls'), 'public class PW_ProviderSlotsGuard {}\n');
            assert.deepEqual([...presentGuards(root, guarded).keys()].sort(), [
                'PW_Background_Check__c',
                'PW_Expense_Claim__c'
            ]);
        } finally {
            rmSync(root, { recursive: true, force: true });
        }
    });

    it('turns the guard on around the inserts of a guarded object only', () => {
        const providers = apexFiles(model, guarded).get(PROVIDERS) ?? '';
        assert.match(builder(providers, 'BackgroundCheckBuilder'), /\.byGuard\(new ProviderSlotsGuardSwitch\(\)\)/);
        assert.match(builder(providers, 'ExpenseClaimBuilder'), /\.byGuard\(new ProviderSlotsGuardSwitch\(\)\)/);
        assert.doesNotMatch(builder(providers, 'ProviderOutboxBuilder'), /byGuard/);
        assert.match(providers, /private class ProviderSlotsGuardSwitch implements PW_TestDataFactoryEngine\.Guard/);
        assert.match(providers, /PW_ProviderSlotsGuard\.turnOn\(\);/);
        assert.match(providers, /PW_ProviderSlotsGuard\.turnOff\(\);/);
    });

    it('lets a test save one insert of a guarded object unguarded, as a person by hand (A41)', () => {
        const files = apexFiles(model, guarded);
        const engine = files.get(ENGINE) ?? '';
        assert.match(engine, /public PW_TestDataFactoryEngine unguarded\(\) \{\s+unguardedOnce = true;/);
        assert.match(
            engine,
            /Boolean byHand = unguardedOnce;\s+unguardedOnce = false;\s+if \(guard == null \|\| byHand\) \{\s+return save\(records\);/
        );
        const providers = files.get(PROVIDERS) ?? '';
        for (const name of ['BackgroundCheckBuilder', 'ExpenseClaimBuilder']) {
            assert.match(
                builder(providers, name),
                new RegExp(`public ${name} unguarded\\(\\) \\{\\s+factory\\.unguarded\\(\\);\\s+return this;`)
            );
        }
        assert.doesNotMatch(builder(providers, 'ProviderOutboxBuilder'), /unguarded/);
        assert.doesNotMatch(engine, /unguardedOnce = true;[\s\S]*unguardedOnce = true;/, 'only unguarded() opts out');
    });

    it('names no guard class when none is in the repository', () => {
        for (const [file, body] of apexFiles(model)) {
            assert.doesNotMatch(body, /PW_ProviderSlotsGuard|byGuard\(new/, file);
        }
    });

    it('turns the guard off even when the insert fails, in test-only classes', () => {
        const files = apexFiles(model, guarded);
        const engine = files.get(ENGINE) ?? '';
        assert.match(engine, /public interface Guard \{/);
        assert.match(engine, /public PW_TestDataFactoryEngine byGuard\(Guard guard\)/);
        assert.match(
            engine,
            /guard\.turnOn\(\);\s+try \{\s+return save\(records\);\s+\} finally \{\s+guard\.turnOff\(\);/
        );
        assert.equal(engine.match(/return saveGuarded\(records\);/g)?.length, 2);
        for (const [file, body] of files) {
            if (file.endsWith('.cls') && !file.endsWith('PW_TestDataFactoryTest.cls')) {
                assert.match(
                    body,
                    /^@IsTest\(critical=true\)$/m,
                    `${file} must be test-only, so the guard switch is no public hook`
                );
            }
        }
    });
});
