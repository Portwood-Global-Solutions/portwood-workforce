// A42: a chapter share must not show a staff persona records it could not see already. Run: npm run test:model
//
// Chapters.shareChapterRecords shares Private records Read/Edit with the packaged PW_All_Staff group
// (no chapter, or Chapters off) or with a chapter's group (its Chapter Coordinator and Chapter Staff).
// A share never gives more than a persona's object access, so a staff persona that can read an object
// without View All would read every record the share names. Shift leads had Read on Placement and event
// staff Read/Edit on Team Day Request that way; A42 takes both away while the maintainer decides.

import assert from 'node:assert/strict';
import { dirname, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { objectLetters } from './access.ts';
import { loadModel } from './model.ts';
import { personaGrants } from './permissions.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
/** The reasons whose shares go to groups of staff, never to one person. */
const GROUP_REASONS = new Set(['PW_All_Staff__c', 'PW_Chapter_Member__c']);
/** Personas a chapter's group or PW_All_Staff can hold. Chapter Coordinators read through their share by design. */
const STAFF = ['admin', 'coordinator', 'shiftLead', 'eventStaff', 'safetyOfficer'];
/** A42: each persona here sees no record of the object, in a chapter or not. */
const NO_REACH: ReadonlyArray<readonly [string, string]> = [
    ['PW_Placement__c', 'shiftLead'],
    ['PW_Team_Day_Request__c', 'eventStaff']
];

describe('What chapter sharing shows staff (A42)', () => {
    const model = loadModel(ROOT);
    const grants = personaGrants(ROOT, model);
    const persona = (alias: string) => {
        const set = model.permissionSets.find((item) => item.alias === alias);
        assert.ok(set, alias);
        return set;
    };
    const object = (apiName: string) => {
        const found = model.objects.find((item) => item.apiName === apiName);
        assert.ok(found, apiName);
        return found;
    };

    it('gives shift leads nothing on Placement and event staff nothing on Team Day Request', () => {
        for (const [apiName, alias] of NO_REACH) {
            assert.deepEqual([...objectLetters(object(apiName), persona(alias))], [], `${alias} on ${apiName}`);
            const granted = (grants.get(alias)?.objects ?? []).filter(
                (grant) =>
                    grant.object === apiName &&
                    (grant.allowRead ||
                        grant.allowCreate ||
                        grant.allowEdit ||
                        grant.allowDelete ||
                        grant.viewAllRecords)
            );
            assert.deepEqual(granted, [], `${alias} gets ${apiName} from a fragment`);
        }
    });

    it('shows no staff persona a shared record it could not read already', () => {
        const widened: string[] = [];
        for (const item of model.objects) {
            if (item.sharing !== 'Private' || !item.sharingReasons.some((reason) => GROUP_REASONS.has(reason.name))) {
                continue;
            }
            for (const alias of STAFF) {
                const letters = objectLetters(item, persona(alias));
                if (letters.has('R') && !letters.has('V') && !letters.has('M')) {
                    widened.push(`${alias} on ${item.apiName}`);
                }
            }
        }
        assert.deepEqual(widened, []);
    });

    it('still checks the objects A23 and PLT-002 share', () => {
        const shared = model.objects.filter((item) =>
            item.sharingReasons.some((reason) => GROUP_REASONS.has(reason.name))
        );
        assert.ok(shared.length >= 26, `found ${shared.length}`);
        assert.ok(shared.some((item) => item.apiName === 'PW_Placement__c'));
        assert.ok(shared.some((item) => item.apiName === 'PW_Team_Day_Request__c'));
    });
});
