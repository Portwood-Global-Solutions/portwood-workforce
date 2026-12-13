import { describe, expect, it } from 'vitest';
import {
  createMemoryDraftAdapter,
  createStaticCustomFieldsAdapter,
} from './adapters';

describe('memory drafts', () => {
  it('saves, lists, loads, updates, and deletes drafts', async () => {
    const drafts = createMemoryDraftAdapter({
      now: () => new Date('2027-01-04T10:00:00Z'),
      seed: [
        {
          wizardId: 'other',
          stepId: 'a',
          stepNumber: 1,
          title: 'Seeded',
          answers: {},
        },
      ],
    });
    const saved = await drafts.saveDraft({
      wizardId: 'w',
      stepId: 's',
      stepNumber: 2,
      title: 'T',
      answers: { a: 'b' },
    });
    expect(saved).toEqual({
      draftId: 'draft-2',
      savedAt: '2027-01-04T10:00:00.000Z',
    });
    expect((await drafts.listDrafts()).map(d => d.title)).toEqual([
      'Seeded',
      'T',
    ]);
    expect((await drafts.listDrafts('w')).map(d => d.draftId)).toEqual([
      'draft-2',
    ]);
    await drafts.saveDraft({
      draftId: 'draft-2',
      wizardId: 'w',
      stepId: 't',
      stepNumber: 3,
      title: 'T2',
      answers: {},
    });
    expect(await drafts.loadDraft('draft-2')).toMatchObject({
      stepId: 't',
      title: 'T2',
    });
    await drafts.deleteDraft('draft-2');
    expect(await drafts.loadDraft('draft-2')).toBeNull();
  });
});

describe('static custom fields', () => {
  it('returns the fields for an object, or none', async () => {
    const adapter = createStaticCustomFieldsAdapter({
      PW_Shift__c: [{ kind: 'text', name: 'X__c', label: 'X' }],
    });
    expect(
      await adapter.getRequiredFields({ objectApiName: 'PW_Shift__c' })
    ).toHaveLength(1);
    expect(
      await adapter.getRequiredFields({ objectApiName: 'Other__c' })
    ).toEqual([]);
    expect(
      await createStaticCustomFieldsAdapter().getRequiredFields({
        objectApiName: 'PW_Shift__c',
      })
    ).toEqual([]);
  });
});
