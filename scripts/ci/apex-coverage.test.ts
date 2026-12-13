// Tests for the Apex coverage gate's rules (scripts/ci/apex-coverage.ts). Run: npm run test:ci-scripts

import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it } from 'node:test';
import { REPO_ROOT } from '../lib/common.ts';
import { hasCoverableLines, isTestSource, judge, outerAnnotations, stripCommentsAndStrings } from './apex-coverage.ts';

describe('stripCommentsAndStrings', () => {
    it('blanks comments and strings but keeps line breaks and length', () => {
        const source = "/* a class\n here */ String s = 'class x'; // class y\nInteger i;";
        const stripped = stripCommentsAndStrings(source);
        assert.equal(stripped.length, source.length);
        assert.equal(stripped.split('\n').length, source.split('\n').length);
        assert.doesNotMatch(stripped, /class/);
        assert.match(stripped, /Integer i;/);
    });

    it('handles an escaped quote inside a string', () => {
        assert.doesNotMatch(stripCommentsAndStrings("String s = 'it\\'s a class';"), /class/);
    });
});

describe('isTestSource', () => {
    it('finds @IsTest on the class declaration', () => {
        assert.equal(isTestSource('A.cls', '@IsTest\nprivate class ATest {}'), true);
        assert.equal(isTestSource('A.cls', '@isTest(SeeAllData=false)\npublic with sharing class ATest {}'), true);
        assert.equal(isTestSource('A.cls', '@IsTest(critical=true)\npublic class PW_TestDataFactory {}'), true);
    });

    it('is not fooled by "class" in a doc comment above @IsTest', () => {
        const source = [
            '/**',
            ' * @description The one place Apex tests get records. Each area has a class per object.',
            ' */',
            '@IsTest(critical=true)',
            'public class PW_TestDataFactory {',
            '}'
        ].join('\n');
        assert.equal(isTestSource('PW_TestDataFactory.cls', source), true);
    });

    it('is not fooled by @IsTest in a comment or on a method', () => {
        assert.equal(isTestSource('A.cls', '// @IsTest\npublic class A {}'), false);
        assert.equal(isTestSource('A.cls', '/* @IsTest */ public class A {}'), false);
        assert.equal(isTestSource('A.cls', 'public class A {\n    @IsTest\n    static void t() {}\n}'), false);
    });

    it('reads every annotation stacked on the class', () => {
        assert.deepEqual(outerAnnotations("@RestResource(urlMapping='/x/*')\n@IsTest\nglobal class A {}"), [
            'restresource',
            'istest'
        ]);
        assert.deepEqual(outerAnnotations("@RestResource(urlMapping='/x/*')\nglobal without sharing class A {}"), [
            'restresource'
        ]);
    });

    it('never treats a trigger as a test class', () => {
        assert.equal(
            isTestSource(
                'PW_ShiftTrigger.trigger',
                '@IsTest trigger PW_ShiftTrigger on PW_Shift__c (before insert) {}'
            ),
            false
        );
    });
});

describe('hasCoverableLines', () => {
    it('is false for interfaces and enums', () => {
        assert.equal(hasCoverableLines('A.cls', 'public interface A {\n    void run(List<Id> ids);\n}'), false);
        assert.equal(hasCoverableLines('A.cls', 'public enum Color { RED, GREEN }'), false);
    });

    it('is false for a DTO of plain fields and auto properties', () => {
        const source = [
            '/** A DTO. Its class has no logic. */',
            'global with sharing class PW_ShiftDto {',
            '    @AuraEnabled public String name;',
            '    @AuraEnabled public Integer capacity { get; set; }',
            '    public Date day { get; private set; }',
            '    public class Inner {',
            '        public String note;',
            '    }',
            '    public enum Kind { A, B }',
            '}'
        ].join('\n');
        assert.equal(hasCoverableLines('PW_ShiftDto.cls', source), false);
    });

    it('is true for a method body, a field initializer, or a nested class with logic', () => {
        assert.equal(
            hasCoverableLines(
                'A.cls',
                'public class A {\n    public Integer twice(Integer n) {\n        return n * 2;\n    }\n}'
            ),
            true
        );
        assert.equal(
            hasCoverableLines('A.cls', 'public class A {\n    public static final Integer LIMIT_ROWS = 200;\n}'),
            true
        );
        assert.equal(
            hasCoverableLines(
                'A.cls',
                'public class A {\n    public class B {\n        public B() {\n            run();\n        }\n    }\n}'
            ),
            true
        );
        assert.equal(
            hasCoverableLines(
                'A.cls',
                'public class A {\n    public String name {\n        get { return name.trim(); }\n        set;\n    }\n}'
            ),
            true
        );
    });

    it('does not read annotation parameters as field initializers', () => {
        const source =
            "@RestResource(urlMapping='/portwood/v1/x/*')\nglobal class A {\n    @AuraEnabled(cacheable=true) public String name;\n}";
        assert.equal(hasCoverableLines('A.cls', source), false);
    });

    it('is always true for a trigger', () => {
        assert.equal(hasCoverableLines('T.trigger', 'trigger T on Account (before insert) {}'), true);
    });
});

describe('judge', () => {
    const row = (covered: number, total: number) => ({
        name: 'A',
        totalCovered: covered,
        totalLines: total,
        coveredPercent: total === 0 ? 0 : Math.floor((covered * 100) / total)
    });

    it('passes a class reported as 0 of 0 lines', () => {
        assert.deepEqual(judge(row(0, 0), true, 90), { passed: true, detail: 'no lines to cover (0/0)' });
    });

    it('passes a class with no row and no coverable lines', () => {
        assert.equal(judge(undefined, false, 90).passed, true);
    });

    it('fails a class with no row that has lines to cover', () => {
        assert.equal(judge(undefined, true, 90).passed, false);
    });

    it('keeps the gate for every class with lines', () => {
        assert.equal(judge(row(9, 10), true, 90).passed, true);
        assert.equal(judge(row(89, 100), true, 90).passed, false);
        assert.equal(judge(row(0, 4), false, 90).passed, false);
    });
});

describe('the repository', () => {
    const classes = join(REPO_ROOT, 'force-app', 'core', 'main', 'default', 'classes');
    const source = (name: string) => readFileSync(join(classes, `${name}.cls`), 'utf8');

    it('reads the generated test data factory as a test class', () => {
        assert.equal(isTestSource('PW_TestDataFactory.cls', source('PW_TestDataFactory')), true);
    });

    it('reads every *Test.cls as a test class', () => {
        const tests = readdirSync(classes).filter((name) => name.endsWith('Test.cls'));
        assert.ok(tests.length > 0);
        for (const name of tests) {
            assert.equal(isTestSource(name, readFileSync(join(classes, name), 'utf8')), true, name);
        }
    });
});
