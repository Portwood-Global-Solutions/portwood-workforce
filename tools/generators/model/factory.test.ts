// Tests for the generated test data factory's parents (apex.ts). Run: npm run test:model

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { apexFiles, ownParentFields } from './apex.ts';
import type { Model, ObjectDef } from './model.ts';
import { loadModel } from './model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const ENGINE = 'force-app/core/main/default/classes/PW_TestDataFactoryEngine.cls';
const PEOPLE = 'force-app/core/main/default/classes/PW_TestDataFactoryPeople.cls';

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
        const engine = apexFiles(model).get(ENGINE) ?? '';
        assert.match(engine, /public PW_TestDataFactoryEngine byOwnParent\(String field, String builderType\)/);
        assert.equal(engine.match(/putOwnParents\(records, given\);/g)?.length, 2);
        assert.match(engine, /parent\.engine\(\)\.insertRecords\(records\.size\(\)\)/);
    });
});
