// A48: no permission set grants anything on a protected setting that holds a secret. Run: npm run test:model
//
// PW_Identity_Setting__c.PW_Pepper__c (the sign-in pepper, RT-04) and PW_Intake_Setting__c.PW_Form_Stamp_Key__c
// (the key that signs a public form's formStamp, INT-016) are made by Portwood Apex on first use and read
// only by Portwood Apex in system mode. A grant on either object or field would let a person read the
// secret and forge what it protects.

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { objectLetters } from './access.ts';
import { loadModel } from './model.ts';
import { permissionFiles } from './permissions.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
/** Each secret setting and the field that holds its secret. */
const SECRETS: ReadonlyArray<readonly [string, string]> = [
    ['PW_Identity_Setting__c', 'PW_Pepper__c'],
    ['PW_Intake_Setting__c', 'PW_Form_Stamp_Key__c']
];

describe('secret settings (A48)', () => {
    const model = loadModel(ROOT);

    it('defines each one as a protected hierarchy setting with its secret field', () => {
        for (const [apiName, field] of SECRETS) {
            const object = model.byName.get(apiName);
            assert.ok(object, `${apiName} is in the score`);
            assert.equal(object.kind, 'setting', apiName);
            assert.equal(object.settingType, 'Hierarchy', apiName);
            assert.equal(object.visibility, 'Protected', apiName);
            assert.ok(
                object.fields.some((item) => item.apiName === field),
                `${apiName}.${field} is in the score`
            );
        }
    });

    it('gives no persona any access to them', () => {
        const granted = SECRETS.flatMap(([apiName]) => {
            const object = model.byName.get(apiName);
            return object === undefined
                ? []
                : model.permissionSets
                      .filter((set) => objectLetters(object, set).size > 0)
                      .map((set) => `${set.apiName} on ${apiName}`);
        });
        assert.deepEqual(granted, []);
    });

    it('names them in no generated permission set file', () => {
        const found: string[] = [];
        for (const [file, body] of permissionFiles(ROOT, model)) {
            for (const [apiName] of SECRETS) {
                if (body.includes(apiName)) {
                    found.push(`${file} names ${apiName}`);
                }
            }
        }
        assert.deepEqual(found, []);
    });
});
