// A42: a chapter share must not show a staff persona records it could not see already. Run: npm run test:model
//
// Chapters.shareChapterRecords shares Private records Read/Edit with the packaged PW_All_Staff group
// (no chapter, or Chapters off) or with a chapter's group (its Chapter Coordinator and Chapter Staff).
// A share never gives more than a persona's object access, so a staff persona that can read an object
// without View All would read every record the share names. Shift leads had Read on Placement and event
// staff Read/Edit on Team Day Request that way; A42 takes both away while the maintainer decides.
//
// A43: the one allowed exception is a Placement's Staff Supervisor. Shift leads may hold Read (never
// View All) on Placement only while the Supervisor sharing reason, the custom permission
// PW_Supervised_Placements_Only, and the active restriction rule (Staff Supervisor = the user) are all
// in the repository, so the All Staff and Chapter Member shares still show them no other Placement.
// A46: the maintainer chose "Only their own", so shift leads hold that Read now; the model generator
// writes the rule and the permission from score/model/permission-sets.yaml.

import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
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
/**
 * A42: each persona here sees no record of the object, in a chapter or not. A46: event staff get Team
 * Day Requests for their own events only once Events name their staff; until then, none.
 */
const NO_REACH: ReadonlyArray<readonly [string, string]> = [['PW_Team_Day_Request__c', 'eventStaff']];
/** A43: the one persona that may read an object without View All, and only the rows it supervises. */
const SUPERVISED = {
    object: 'PW_Placement__c',
    persona: 'shiftLead',
    reason: 'PW_Supervisor__c',
    field: 'PW_Supervisor_User__c',
    permission: 'PW_Supervised_Placements_Only',
    rule: 'force-app/core/main/default/restrictionRules/PW_Placement_Supervised_Only.rule-meta.xml'
};

describe('What chapter sharing shows staff (A42, A43)', () => {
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
    const fragmentGrants = (alias: string, apiName: string) =>
        (grants.get(alias)?.objects ?? []).filter((grant) => grant.object === apiName);

    /** Why a persona's Read without View All on this object is not allowed; '' when it is. */
    const supervisedOnly = (apiName: string, alias: string): string => {
        if (apiName !== SUPERVISED.object || alias !== SUPERVISED.persona) {
            return 'not the Staff Supervisor exception';
        }
        if (!object(apiName).sharingReasons.some((reason) => reason.name === SUPERVISED.reason)) {
            return `${apiName} lacks the ${SUPERVISED.reason} sharing reason`;
        }
        if (!(grants.get(alias)?.customPermissions ?? []).includes(SUPERVISED.permission)) {
            return `${alias} lacks the custom permission ${SUPERVISED.permission}`;
        }
        const rule = resolve(ROOT, SUPERVISED.rule);
        if (!existsSync(rule)) {
            return `no restriction rule at ${SUPERVISED.rule}`;
        }
        const body = readFileSync(rule, 'utf8');
        const holds =
            /<active>true<\/active>/.test(body) &&
            body.includes(SUPERVISED.permission) &&
            new RegExp(`${SUPERVISED.field}\\s*=\\s*\\$User\\.Id`).test(body);
        return holds
            ? ''
            : `${SUPERVISED.rule} is not active on ${SUPERVISED.field} = $User.Id for ${SUPERVISED.permission}`;
    };

    it('gives event staff nothing on Team Day Request', () => {
        for (const [apiName, alias] of NO_REACH) {
            assert.deepEqual([...objectLetters(object(apiName), persona(alias))], [], `${alias} on ${apiName}`);
            const granted = fragmentGrants(alias, apiName).filter(
                (grant) =>
                    grant.allowRead || grant.allowCreate || grant.allowEdit || grant.allowDelete || grant.viewAllRecords
            );
            assert.deepEqual(granted, [], `${alias} gets ${apiName} from a fragment`);
        }
    });

    it('gives shift leads at most Read on Placement, and Read only with the supervisor rule', () => {
        const letters = [...objectLetters(object(SUPERVISED.object), persona(SUPERVISED.persona))].sort();
        assert.ok(
            letters.length === 0 || (letters.length === 1 && letters[0] === 'R'),
            `shiftLead has ${letters.join('')}`
        );
        const wider = fragmentGrants(SUPERVISED.persona, SUPERVISED.object).filter(
            (grant) =>
                grant.allowCreate ||
                grant.allowEdit ||
                grant.allowDelete ||
                grant.viewAllRecords ||
                grant.modifyAllRecords
        );
        assert.deepEqual(wider, [], 'shiftLead gets more than Read on Placement from a fragment');
        if (letters.includes('R')) {
            assert.equal(supervisedOnly(SUPERVISED.object, SUPERVISED.persona), '');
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
                    const why = supervisedOnly(item.apiName, alias);
                    if (why !== '') {
                        widened.push(`${alias} on ${item.apiName}: ${why}`);
                    }
                }
            }
        }
        assert.deepEqual(widened, []);
    });

    it('declares the Supervisor reason on Placement beside the group reasons (A43)', () => {
        const reasons = object(SUPERVISED.object).sharingReasons.map((reason) => reason.name);
        assert.ok(reasons.includes(SUPERVISED.reason), reasons.join(', '));
        assert.ok(reasons.includes('PW_Chapter_Member__c'), reasons.join(', '));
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
