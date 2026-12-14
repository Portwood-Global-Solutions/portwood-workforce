// Tests for the Apex the contracts generator writes. Run: npm run test:contracts
//
// Aura fills a custom Apex parameter through property setters and skips plain fields, so a DTO that an
// LWC or Flow screen sends to an @AuraEnabled method reaches Apex empty unless every field is a
// { get; set; } property (GRP-009: the members card's save reached Apex as [{}]).

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { AURA_INPUT_TEST, CORE_DIR, apexType, auraInputTypes, dtoName, emitApex } from './lib/apex.ts';
import { loadContracts } from './lib/model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');

describe('DTOs that LWCs and Flow screens send to Apex', () => {
    const set = loadContracts(ROOT);
    const files = emitApex(set);
    const auraInputs = auraInputTypes(set);
    const source = (name: string): string => files.get(`${CORE_DIR}/${dtoName(name)}.cls`) ?? '';

    it('include the members card input and the partner report date range', () => {
        assert.ok(auraInputs.has('MemberInput'), 'Groups.addMembers sends MemberInput');
        assert.ok(auraInputs.has('DateRange'), 'Groups.getPartnerReport sends DateRange');
    });

    it('declare every field with a getter and a setter', () => {
        assert.ok(auraInputs.size > 0);
        const missing: string[] = [];
        for (const name of auraInputs) {
            const def = set.types.get(name);
            assert.ok(def, `${name} is a contract type`);
            const text = source(name);
            for (const field of def.fields) {
                if (!text.includes(`public ${apexType(field.type)} ${field.name} { get; set; }`)) {
                    missing.push(`${dtoName(name)}.${field.name}`);
                }
            }
        }
        assert.deepEqual(missing, [], 'these Aura input fields have no { get; set; }');
    });

    it('leave DTOs that only come back from Apex as plain fields', () => {
        assert.ok(!auraInputs.has('GroupView'));
        assert.match(source('GroupView'), /public String name;/);
    });

    it('each get a generated test that sets and reads every property', () => {
        const test = files.get(`${CORE_DIR}/${AURA_INPUT_TEST}.cls`) ?? '';
        for (const name of auraInputs) {
            assert.ok(
                test.includes(`ApexClass:${dtoName(name)}`),
                `${AURA_INPUT_TEST} names ${dtoName(name)} in testFor`
            );
            const def = set.types.get(name);
            for (const field of def?.fields ?? []) {
                assert.ok(
                    test.includes(`dto.${field.name} = `),
                    `${AURA_INPUT_TEST} sets ${dtoName(name)}.${field.name}`
                );
            }
        }
    });
});
