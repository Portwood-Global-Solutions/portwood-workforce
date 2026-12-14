// A40: no permission set gets Create on a Portwood event except the error log's. Run: npm run test:model
//
// With Create a person could publish an event an Apex subscriber trusts (A39: Application Submitted starts
// auto-approve; RT-21: a provider request pays money). Portwood publishes those from the outbox's
// change-event trigger as the Automated Process user, which needs no permission set.

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { objectLetters } from './access.ts';
import { loadModel } from './model.ts';
import { permissionFiles } from './permissions.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
/** PW_ErrorLog publishes as whoever hit the error, so everyone needs Create on it (RT-05). */
const PUBLISHED_BY_PEOPLE = new Set(['PW_Error_Log_Event__e']);

describe('Create on Portwood events (A40)', () => {
    const model = loadModel(ROOT);
    const events = model.objects.filter((object) => object.kind === 'event');

    it('finds the events', () => {
        assert.ok(events.length >= 5, `found ${events.map((event) => event.apiName).join(', ')}`);
    });

    it('grants no permission set Create on an event but the error log', () => {
        const granted = events.flatMap((event) =>
            model.permissionSets
                .filter((set) => objectLetters(event, set).has('C') && !PUBLISHED_BY_PEOPLE.has(event.apiName))
                .map((set) => `${set.apiName} on ${event.apiName}`)
        );
        assert.deepEqual(granted, []);
    });

    it('writes no Create on an event into any generated permission set file', () => {
        const names = new Set(events.map((event) => event.apiName));
        const found: string[] = [];
        for (const [file, body] of permissionFiles(ROOT, model)) {
            for (const block of body.match(/<objectPermissions>[\s\S]*?<\/objectPermissions>/g) ?? []) {
                const object = /<object>([^<]+)<\/object>/.exec(block)?.[1] ?? '';
                if (names.has(object) && !PUBLISHED_BY_PEOPLE.has(object) && /<allowCreate>true</.test(block)) {
                    found.push(`${file}: ${object}`);
                }
            }
        }
        assert.deepEqual(found, []);
    });

    it('gives admin only the access the score names on an event', () => {
        const admin = model.permissionSets.find((set) => set.alias === 'admin');
        assert.ok(admin);
        const letters = (apiName: string): string[] => {
            const event = events.find((item) => item.apiName === apiName);
            assert.ok(event, apiName);
            return [...objectLetters(event, admin)].sort();
        };
        assert.deepEqual(letters('PW_Application_Submitted__e'), ['R']);
        assert.deepEqual(letters('PW_Assignment_Changed__e'), ['R']);
        assert.deepEqual(letters('PW_Waiver_Accepted__e'), ['R']);
        assert.deepEqual(letters('PW_Provider_Request__e'), []);
        assert.deepEqual(letters('PW_Error_Log_Event__e'), ['C', 'R']);
    });
});
