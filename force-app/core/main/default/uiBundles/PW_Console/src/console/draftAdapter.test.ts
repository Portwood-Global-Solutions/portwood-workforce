import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type WizardDraftInput,
  type WizardDraftView,
} from '@/api/generated';
import { createMockTransport, sample } from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { wizardDraftFixtures } from '@/test/fixtures';
import type { WizardDraft } from '@/wizard';
import {
  createSetupDraftAdapter,
  draftErrorKey,
  isDraftGone,
  readDraftPayload,
  toWizardDraft,
  writeDraftPayload,
} from './draftAdapter';

const { t } = createTranslator('en', { strict: true });

/** The fixtures' Wizard Draft records, as the Setup service answers them. */
function fixtureViews(): WizardDraftView[] {
  return wizardDraftFixtures.map((record, index) =>
    sample('WizardDraftView', {
      draftId: record.Id,
      wizardKey: record.PW_Wizard_Name__c,
      title: record.PW_Title__c ?? '',
      stepKey: record.PW_Step__c ?? '',
      payloadJson: JSON.stringify({
        stepNumber: index + 2,
        answers: { name: record.PW_Title__c },
      }),
    })
  );
}

/** A Setup service on the mock transport that keeps what it is given. */
function fakeSetup(seed: WizardDraftView[] = []) {
  const store = new Map(seed.map(view => [view.draftId, view]));
  let counter = 0;
  const transport = createMockTransport({
    handlers: {
      'Setup.saveWizardDraft': ({ input }: { input: WizardDraftInput }) => {
        if (input.draftId && !store.has(input.draftId)) {
          throw new PwApiError(
            'PW_Error_Set_Draft_Gone',
            'Setup.saveWizardDraft'
          );
        }
        const draftId = input.draftId ?? `a1UPW0000000${++counter}AAA`;
        const view = sample('WizardDraftView', {
          draftId,
          wizardKey: input.wizardKey,
          title: input.title,
          stepKey: input.stepKey,
          payloadJson: input.payloadJson,
          updatedAt: `2027-03-06T15:0${counter}:00.000Z`,
        });
        store.set(draftId, view);
        return view;
      },
      'Setup.listWizardDrafts': () => [...store.values()],
      'Setup.discardWizardDraft': ({ draftId }: { draftId: string }) => {
        if (!store.delete(draftId)) {
          throw new PwApiError(
            'PW_Error_Set_Draft_Gone',
            'Setup.discardWizardDraft'
          );
        }
        return [...store.values()];
      },
    },
  });
  const adapter = createSetupDraftAdapter(createConsoleClient(transport).setup);
  return { adapter, transport, store };
}

const draft: WizardDraft = {
  wizardId: 'new-shift-schedule',
  stepId: 'role',
  stepNumber: 3,
  title: 'Food Sort program',
  answers: { program: 'food-pantry', repeat: true, notes: undefined },
};

describe('the Setup drafts adapter', () => {
  it('saves, lists, loads, and throws away drafts through the generated client', async () => {
    const { adapter, transport } = fakeSetup();
    const saved = await adapter.saveDraft(draft);
    expect(saved.draftId).toBeTruthy();
    expect(saved.savedAt).toMatch(/^2027-03-06T/);

    expect(await adapter.listDrafts()).toHaveLength(1);
    expect((await adapter.loadDraft(saved.draftId))?.title).toBe(
      'Food Sort program'
    );
    await adapter.deleteDraft(saved.draftId);
    expect(await adapter.listDrafts()).toEqual([]);

    expect(transport.calls.map(call => call.key)).toEqual([
      'Setup.saveWizardDraft',
      'Setup.listWizardDrafts',
      'Setup.listWizardDrafts',
      'Setup.discardWizardDraft',
      'Setup.listWizardDrafts',
    ]);
    expect(transport.calls[0]?.input).toEqual({
      input: {
        draftId: undefined,
        wizardKey: 'new-shift-schedule',
        title: 'Food Sort program',
        stepKey: 'role',
        payloadJson: JSON.stringify({
          stepNumber: 3,
          answers: { program: 'food-pantry', repeat: true },
        }),
      },
    });
  });

  it('gives back the same answers and step number after a save and a load', async () => {
    const { adapter } = fakeSetup();
    const { draftId, savedAt } = await adapter.saveDraft(draft);
    expect(await adapter.loadDraft(draftId)).toEqual({
      draftId,
      wizardId: 'new-shift-schedule',
      stepId: 'role',
      stepNumber: 3,
      title: 'Food Sort program',
      answers: { program: 'food-pantry', repeat: true },
      savedAt,
    });
  });

  it('saves over the same draft when Stop is pressed again', async () => {
    const { adapter, store } = fakeSetup();
    const first = await adapter.saveDraft(draft);
    const second = await adapter.saveDraft({
      ...draft,
      draftId: first.draftId,
      stepNumber: 4,
      stepId: 'review',
    });
    expect(second.draftId).toBe(first.draftId);
    expect(store.size).toBe(1);
    expect((await adapter.loadDraft(first.draftId))?.stepNumber).toBe(4);
  });

  it('leaves picked files out, since they cannot travel as JSON', async () => {
    const { adapter } = fakeSetup();
    const file = new File(['x'], 'roster.csv');
    const { draftId } = await adapter.saveDraft({
      ...draft,
      answers: { program: 'food-pantry', roster: [file] },
    });
    expect((await adapter.loadDraft(draftId))?.answers).toEqual({
      program: 'food-pantry',
    });
  });

  it('cuts a long title to the 120 characters the contract allows', async () => {
    const { adapter, transport } = fakeSetup();
    await adapter.saveDraft({ ...draft, title: 'a'.repeat(200) });
    const input = transport.calls[0]?.input as { input: WizardDraftInput };
    expect(input.input.title).toHaveLength(120);
  });

  it('refuses answers too big to save, without calling the service', async () => {
    const { adapter, transport } = fakeSetup();
    const error = await adapter
      .saveDraft({ ...draft, answers: { notes: 'a'.repeat(131072) } })
      .catch((e: unknown) => e);
    expect(error).toBeInstanceOf(PwApiError);
    expect((error as PwApiError).labelKey).toBe('PW_Error_Validation');
    expect(transport.calls).toEqual([]);
  });

  it('loads the fixture drafts and filters them by wizard', async () => {
    const { adapter } = fakeSetup(fixtureViews());
    const all = await adapter.listDrafts();
    expect(all.map(d => d.wizardId)).toEqual(['PW_Send_Message', 'PW_Apply']);
    const apply = await adapter.listDrafts('PW_Apply');
    expect(apply).toHaveLength(1);
    expect(apply[0]).toMatchObject({
      stepId: 'schedule',
      stepNumber: 3,
      answers: { name: 'Volunteers greet guests and hand out meal kits.' },
    });
  });

  it('loads 200 drafts in one call and filters them by wizard without a second call', async () => {
    const views = Array.from({ length: 200 }, (_, i) =>
      sample('WizardDraftView', {
        draftId: `a1UPW${String(i).padStart(10, '0')}AAA`,
        wizardKey: i % 2 === 0 ? 'new-program' : 'new-event',
        payloadJson: JSON.stringify({ stepNumber: 2, answers: {} }),
      })
    );
    const { adapter, transport } = fakeSetup(views);
    const programs = await adapter.listDrafts('new-program');
    expect(programs).toHaveLength(100);
    expect(programs.every(d => d.wizardId === 'new-program')).toBe(true);
    expect(transport.calls).toHaveLength(1);
  });

  it('finds no draft when someone finished or deleted it', async () => {
    const { adapter } = fakeSetup(fixtureViews());
    expect(await adapter.loadDraft('a1UPW00000000099AA')).toBeNull();
  });

  it('passes on "Someone finished or deleted this draft." when Stop saves over a gone draft', async () => {
    const { adapter } = fakeSetup();
    const error = await adapter
      .saveDraft({ ...draft, draftId: 'a1UPW00000000099AA' })
      .catch((e: unknown) => e);
    expect(isDraftGone(error)).toBe(true);
    expect(t(draftErrorKey(error))).toBe(
      'Someone finished or deleted this draft.'
    );
  });

  it('keeps the answers and gives the plain message when a save fails', async () => {
    const transport = createMockTransport({
      failures: { 'Setup.saveWizardDraft': 'PW_Error_Validation' },
    });
    const adapter = createSetupDraftAdapter(
      createConsoleClient(transport).setup
    );
    const answers = { ...draft.answers };
    const error = await adapter.saveDraft(draft).catch((e: unknown) => e);
    expect(isDraftGone(error)).toBe(false);
    expect(t(draftErrorKey(error))).toBe(
      'We could not save your work. Please try again.'
    );
    expect(draft.answers).toEqual(answers);
  });

  it('treats throwing away a draft that is already gone as done', async () => {
    const { adapter } = fakeSetup();
    await expect(
      adapter.deleteDraft('a1UPW00000000099AA')
    ).resolves.toBeUndefined();
  });

  it('passes on other errors when throwing a draft away', async () => {
    const transport = createMockTransport({
      failures: { 'Setup.discardWizardDraft': 'PW_Error_Validation' },
    });
    const adapter = createSetupDraftAdapter(
      createConsoleClient(transport).setup
    );
    await expect(adapter.deleteDraft('a1UPW00000000012AA')).rejects.toThrow(
      PwApiError
    );
  });
});

describe('draft payloads', () => {
  it('round-trips the step number and answers', () => {
    expect(readDraftPayload(writeDraftPayload(draft))).toEqual({
      stepNumber: 3,
      answers: { program: 'food-pantry', repeat: true },
    });
  });

  it.each([
    ['not JSON', '{oops'],
    ['an empty object', '{}'],
    ['a list', '[1,2]'],
    ['null', 'null'],
    ['a bad step number', '{"stepNumber":-2,"answers":"x"}'],
  ])('reads %s as step 1 with no answers', (_name, payloadJson) => {
    expect(readDraftPayload(payloadJson)).toEqual({
      stepNumber: 1,
      answers: {},
    });
  });

  it('drops answers that are not text or yes/no', () => {
    expect(
      readDraftPayload(
        '{"stepNumber":2,"answers":{"a":"x","b":false,"c":{"d":1},"e":7}}'
      )
    ).toEqual({ stepNumber: 2, answers: { a: 'x', b: false } });
  });

  it('maps the mock service sample to a draft', () => {
    expect(toWizardDraft(sample('WizardDraftView'))).toMatchObject({
      wizardId: 'sample.key',
      stepNumber: 1,
      answers: {},
    });
  });
});
