// Generated Apex stays under Code Analyzer's class complexity level (A45). Run: npm run test:model

import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { staffTests } from '../contracts/lib/apex.ts';
import { loadContracts } from '../contracts/lib/model.ts';
import { apexFiles, guardedObjects } from './apex.ts';
import { CLASS_COMPLEXITY_LIMIT, CLASS_REPORT_LEVEL, classComplexities, overComplexityLimit } from './complexity.ts';
import { loadModel } from './model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');

function apexClasses(folder: string, found: string[] = []): string[] {
    for (const name of readdirSync(folder)) {
        const path = join(folder, name);
        if (statSync(path).isDirectory()) {
            if (name !== 'node_modules' && name !== 'uiBundles') {
                apexClasses(path, found);
            }
        } else if (name.endsWith('.cls')) {
            found.push(path);
        }
    }
    return found;
}

describe('the complexity estimate (A45)', () => {
    it('counts 1 a method plus each if, loop, catch, ternary, when, &&, and ||', () => {
        const source = [
            'public class Sample {',
            '    public Integer a(Integer x) {',
            "        String s = 'if (x) { && || ? }'; // if (y) && ||",
            '        /* for (;;) { } */',
            '        if (x > 1 && x < 9 || x == 0) { return 1; }',
            '        for (Integer i = 0; i < x; i++) { while (false) { } }',
            '        try { x++; } catch (Exception e) { x--; }',
            '        switch on x { when 1 { x++; } when else { x--; } }',
            '        return x > 2 ? x : null ?? 0;',
            '    }',
            '    public Sample() { }',
            '    private class Inner {',
            '        void b() { if (true) { } }',
            '    }',
            '}'
        ].join('\n');
        const totals = classComplexities(source);
        // a: 1 + if + && + || + for + while + catch + when + ternary = 9; the constructor 1.
        assert.equal(totals.get('Sample'), 10);
        assert.equal(totals.get('Inner'), 2, 'an inner class counts on its own');
        assert.equal(CLASS_COMPLEXITY_LIMIT, CLASS_REPORT_LEVEL - 1);
    });

    it('splits the ProviderSlots contract test, which Code Analyzer reported at 45', () => {
        const set = loadContracts(ROOT);
        const providers = set.contracts.find((contract) => contract.service === 'ProviderSlots');
        assert.ok(providers);
        assert.ok(staffTests(providers).length > 1, 'ProviderSlots is split per part');
    });
});

describe('generated Apex stays under the class complexity level (A45)', () => {
    it('keeps every generated class in force-app at or under the limit', () => {
        const over: string[] = [];
        for (const path of apexClasses(join(ROOT, 'force-app'))) {
            const source = readFileSync(path, 'utf8');
            if (!source.includes('GENERATED')) {
                continue;
            }
            for (const finding of overComplexityLimit(source)) {
                over.push(`${relative(ROOT, path)}: ${finding}`);
            }
        }
        assert.deepEqual(over, [], `over ${CLASS_COMPLEXITY_LIMIT}`);
    });

    it('keeps the factory engine and its parents helper under the limit, guards included', () => {
        const files = apexFiles(loadModel(ROOT), guardedObjects(ROOT));
        for (const [path, body] of files) {
            if (path.endsWith('.cls')) {
                assert.deepEqual(overComplexityLimit(body), [], path);
            }
        }
        assert.ok(files.has('force-app/core/main/default/classes/PW_TestDataFactoryParents.cls'));
    });

    it('splits a contract test per part only when one class would pass the limit', () => {
        const set = loadContracts(ROOT);
        for (const contract of set.contracts) {
            const tests = staffTests(contract);
            for (const [name, body] of tests) {
                assert.ok(name.length <= 40, `${name} is longer than an Apex class name may be`);
                assert.deepEqual(overComplexityLimit(body), [], name);
            }
            if (tests.length > 1) {
                assert.equal(tests.length, contract.parts.length, contract.service);
                const whole = [...classComplexities(tests.map(([, body]) => body).join('\n'))].reduce(
                    (sum, [, total]) => sum + total,
                    0
                );
                assert.ok(whole > CLASS_COMPLEXITY_LIMIT, `${contract.service} was split without need`);
            } else {
                assert.equal(tests[0]?.[0], `PW_${contract.service}ContractTest`);
            }
        }
    });
});
