import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { createConsoleClient, PwApiError } from '@/api/generated';
import { createMockTransport, sample } from '@/api/mocks';
import { wizardDraftFixtures } from '@/test/fixtures';
import { createConsoleWizardAdapters } from './services';

// Tests run from the bundle folder (vite.config.ts test.root).
const servicesSource = readFileSync(
  resolve(process.cwd(), 'src/console/services.ts'),
  'utf8'
);

const OBJECTS = [
  'PW_Shift__c',
  'PW_Program__c',
  'PW_Event__c',
  'PW_Role__c',
  'Contact',
];

describe('the Console wizard adapters', () => {
  it('import nothing from the demo or the mocks', () => {
    const imports = [...servicesSource.matchAll(/from\s+'([^']+)'/g)].map(
      m => m[1]
    );
    expect(imports.length).toBeGreaterThan(0);
    for (const path of imports) {
      expect(path).not.toMatch(/(^|\/)demo(\/|$)/);
      expect(path).not.toMatch(/api\/mocks/);
    }
  });

  it('ask for no extra fields on any object', async () => {
    const { customFields } = createConsoleWizardAdapters();
    for (const objectApiName of OBJECTS) {
      expect(await customFields.getRequiredFields({ objectApiName })).toEqual(
        []
      );
    }
    expect(
      await customFields.getRequiredFields({
        objectApiName: 'PW_Shift__c',
        fieldSetName: 'PW_Wizard',
      })
    ).toEqual([]);
  });

  it('save and list drafts through Setup on the client they are given', async () => {
    const record = wizardDraftFixtures[0];
    const transport = createMockTransport({
      handlers: {
        'Setup.listWizardDrafts': () => [
          sample('WizardDraftView', {
            draftId: record?.Id,
            wizardKey: record?.PW_Wizard_Name__c,
            stepKey: record?.PW_Step__c ?? '',
            payloadJson: '{"stepNumber":2,"answers":{"who":"all"}}',
          }),
        ],
      },
    });
    const { drafts } = createConsoleWizardAdapters(
      createConsoleClient(transport)
    );
    await drafts.saveDraft({
      wizardId: 'PW_Send_Message',
      stepId: 'people',
      stepNumber: 2,
      title: 'Reminder',
      answers: { who: 'all' },
    });
    const listed = await drafts.listDrafts('PW_Send_Message');
    expect(listed).toHaveLength(1);
    expect(listed[0]).toMatchObject({
      draftId: record?.Id,
      stepId: 'people',
      stepNumber: 2,
      answers: { who: 'all' },
    });
    expect(transport.calls.map(call => call.key)).toEqual([
      'Setup.saveWizardDraft',
      'Setup.listWizardDrafts',
    ]);
  });

  it('use the app client by default, on the fixtures outside the org', async () => {
    const { drafts } = createConsoleWizardAdapters();
    const listed = await drafts.listDrafts();
    expect(listed).toEqual([
      expect.objectContaining({
        wizardId: sample('WizardDraftView').wizardKey,
      }),
    ]);
  });

  it('say a gone draft in plain words and let the next Stop save a new one, and pass on other errors', () => {
    const { errorKey } = createConsoleWizardAdapters();
    const gone = new PwApiError(
      'PW_Error_Set_Draft_Gone',
      'Setup.saveWizardDraft'
    );
    expect(errorKey?.(gone, { phase: 'save', answers: {} })).toEqual({
      key: 'setup.error.draftGone',
      forgetDraft: true,
    });
    const other = new PwApiError(
      'PW_Error_Validation',
      'Setup.saveWizardDraft'
    );
    expect(errorKey?.(other, { phase: 'save', answers: {} })).toBeNull();
  });
});
