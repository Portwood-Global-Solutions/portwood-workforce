// Tests for master-detail sharing (writeRequiresMasterRead) in the model generator. Run: npm run test:model

import assert from 'node:assert/strict';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { after, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { metadataFiles } from './metadata.ts';
import { loadModel, masterDetailFields, ScoreError } from './model.ts';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const OBJECTS = 'force-app/core/main/default/objects';

describe('master-detail sharing', () => {
    const model = loadModel(ROOT);
    const files = metadataFiles(model);

    it('writes writeRequiresMasterRead true for a master-detail field marked sharing Read', () => {
        for (const path of [
            `${OBJECTS}/PW_Role_Requirement__c/fields/PW_Requirement__c.field-meta.xml`,
            `${OBJECTS}/PW_Chapter_Staff__c/fields/PW_Chapter__c.field-meta.xml`
        ]) {
            assert.match(files.get(path) ?? '', /<writeRequiresMasterRead>true<\/writeRequiresMasterRead>/, path);
        }
    });

    it('leaves every other field without the element', () => {
        const marked = new Set(['PW_Role_Requirement__c.PW_Requirement__c', 'PW_Chapter_Staff__c.PW_Chapter__c']);
        for (const object of model.objects) {
            for (const field of object.fields) {
                const key = `${object.apiName}.${field.apiName}`;
                const xml = files.get(`${OBJECTS}/${object.apiName}/fields/${field.apiName}.field-meta.xml`) ?? '';
                assert.equal(xml.includes('writeRequiresMasterRead'), marked.has(key), key);
            }
        }
    });

    it('keeps the Role master on Role Requirement at read/write sharing', () => {
        const roleRequirement = model.byName.get('PW_Role_Requirement__c');
        const masters = roleRequirement === undefined ? [] : masterDetailFields(roleRequirement);
        assert.deepEqual(
            masters.map((field) => [field.apiName, field.masterSharing]),
            [
                ['PW_Role__c', undefined],
                ['PW_Requirement__c', 'Read']
            ]
        );
    });

    it('matches the committed object and field files, so a fresh run changes nothing', () => {
        for (const [path, text] of files) {
            assert.equal(readFileSync(join(ROOT, path), 'utf8'), text, path);
        }
    });
});

describe('staff sharing in the model', () => {
    const model = loadModel(ROOT);

    it('defines Chapter Staff: master-detail to Chapter, a User, one record per chapter and user', () => {
        const staff = model.byName.get('PW_Chapter_Staff__c');
        assert.ok(staff);
        assert.equal(staff.sharing, 'ControlledByParent');
        const chapter = staff.fields.find((field) => field.apiName === 'PW_Chapter__c');
        const user = staff.fields.find((field) => field.apiName === 'PW_User__c');
        assert.equal(chapter?.type, 'MasterDetail');
        assert.equal(chapter.referenceTo, 'PW_Chapter__c');
        assert.equal(user?.type, 'Lookup');
        assert.equal(user.referenceTo, 'User');
        assert.deepEqual([...staff.sampleUnique].sort(), ['PW_Chapter__c', 'PW_User__c']);
        assert.deepEqual([...(staff.access.get('coordinator') ?? [])].sort(), ['C', 'D', 'E', 'R']);
        assert.deepEqual([...(staff.access.get('chapterCoordinator') ?? [])], ['R']);
    });

    // A23 (CHP-010 to CHP-012) shares these with All Staff; PLT-002 added its five.
    it('declares the All Staff sharing reason on the A23 and PLT-002 objects', () => {
        const shared = model.objects
            .filter((object) => object.sharingReasons.some((reason) => reason.name === 'PW_All_Staff__c'))
            .map((object) => object.apiName)
            .sort();
        assert.deepEqual(shared, [
            'PW_Application__c',
            'PW_Availability__c',
            'PW_Background_Check__c',
            'PW_Chapter__c',
            'PW_Course_Enrollment__c',
            'PW_Course__c',
            'PW_Expense_Claim__c',
            'PW_Impact_Metric__c',
            'PW_Import_Batch__c',
            'PW_Intake_Form__c',
            'PW_Milestone__c',
            'PW_Payout_Batch__c',
            'PW_Placement__c',
            'PW_Program__c',
            'PW_Qualification__c',
            'PW_Reference__c',
            'PW_Requirement__c',
            'PW_Screening_Plan__c',
            'PW_Service_Requirement__c',
            'PW_Shift_Swap__c',
            'PW_Staff_Note__c',
            'PW_Survey_Response__c',
            'PW_Tag__c',
            'PW_Team_Day_Request__c',
            'PW_Time_Entry__c',
            'PW_Volunteer_Badge__c',
            'PW_Volunteer_Group__c',
            'PW_Volunteer_Milestone__c',
            'PW_Volunteer_Screening__c',
            'PW_Volunteer_Skill__c',
            'PW_Waiver_Template__c'
        ]);
    });

    it('ships the PW_All_Staff public group with no members', () => {
        const xml = readFileSync(join(ROOT, 'force-app/core/main/default/groups/PW_All_Staff.group-meta.xml'), 'utf8');
        assert.match(xml, /<doesIncludeBosses>false<\/doesIncludeBosses>/);
        assert.doesNotMatch(xml, /<members?>/);
    });
});

describe('master-detail sharing in a broken score', () => {
    const scratch = mkdtempSync(join(tmpdir(), 'pw-sharing-'));
    after(() => rmSync(scratch, { recursive: true, force: true }));

    function withProgramsYaml(edit: (text: string) => string): string {
        const root = mkdtempSync(join(scratch, 'root-'));
        cpSync(join(ROOT, 'score'), join(root, 'score'), { recursive: true });
        const file = join(root, 'score/model/programs.yaml');
        writeFileSync(file, edit(readFileSync(file, 'utf8')));
        return root;
    }

    it('refuses sharing on a field that is not master-detail', () => {
        const root = withProgramsYaml((text) =>
            text.replace('        label: Staff Member\n', '        label: Staff Member\n        sharing: Read\n')
        );
        assert.throws(
            () => loadModel(root),
            (error: unknown) => {
                return error instanceof ScoreError && error.message.includes('only master-detail fields take sharing');
            }
        );
    });

    it('refuses a sharing value other than Read or ReadWrite', () => {
        const root = withProgramsYaml((text) =>
            text.replace(
                '        sharing: Read\n        help: The chapter this person works in.',
                '        sharing: Edit\n        help: The chapter this person works in.'
            )
        );
        assert.throws(
            () => loadModel(root),
            (error: unknown) => {
                return error instanceof ScoreError && error.message.includes('"Edit" is not Read or ReadWrite');
            }
        );
    });

    it('refuses a required lookup to User, which Salesforce cannot save', () => {
        const root = withProgramsYaml((text) =>
            text.replace('        label: Staff Member\n', '        label: Staff Member\n        required: true\n')
        );
        assert.throws(
            () => loadModel(root),
            (error: unknown) => {
                return error instanceof ScoreError && error.message.includes('a lookup to User cannot be required');
            }
        );
    });
});
