# Wizard engine (`src/wizard`)

Every task done more than once is a wizard. You describe the steps as data; the engine draws
them with the rules built in: one question per step, a one-line hint, one blue button to go
(Next, then Publish), one red Stop button that saves a draft, Back as a plain link, errors on
the step in plain words, a review step that reads the answers back as sentences, and a
"What's next?" view after Publish. Import from `@/wizard`.

## A wizard

```tsx
import { Wizard, type Answers, type WizardDefinition } from '@/wizard';

interface ShiftAnswers extends Answers {
  program?: string;
  start?: string;
  end?: string;
}

const newShift: WizardDefinition<ShiftAnswers> = {
  id: 'new-shift',
  titleKey: 'scheduling.newShift.title',
  steps: [
    {
      id: 'program',
      nameKey: 'scheduling.newShift.program.name', // "Program", in the progress list
      questionKey: 'scheduling.newShift.program.question', // "Which program is this for?"
      hintKey: 'scheduling.newShift.program.hint', // one line: why it matters
      helpSlug: 'new-shift', // docs/how-to/new-shift.md
      helpStep: 1,
      fields: [
        {
          kind: 'select',
          name: 'program',
          labelKey: 'scheduling.newShift.program.field',
          required: true,
          options: async () =>
            (await api.listPrograms()).map(p => ({
              value: p.id,
              label: p.name,
            })),
        },
      ],
      defaults: async () => ({ program: (await api.lastUsedProgram())?.id }), // smart default
    },
    {
      id: 'when',
      nameKey: 'scheduling.newShift.when.name',
      questionKey: 'scheduling.newShift.when.question',
      hintKey: 'scheduling.newShift.when.hint',
      helpSlug: 'new-shift',
      helpStep: 2,
      fields: [
        {
          kind: 'time',
          name: 'start',
          labelKey: 'scheduling.newShift.when.start',
          required: true,
        },
        {
          kind: 'time',
          name: 'end',
          labelKey: 'scheduling.newShift.when.end',
          required: true,
        },
      ],
      validate: a =>
        a.start && a.end && a.end <= a.start
          ? [{ field: 'end', key: 'scheduling.newShift.when.endsBeforeStart' }]
          : [],
    },
  ],
  customFields: {
    objectApiName: 'PW_Shift__c',
    helpSlug: 'new-shift',
    helpStep: 3,
  },
  review: {
    helpSlug: 'new-shift',
    helpStep: 4,
    sentences: (a, i18n) => [
      {
        key: 'scheduling.newShift.review.when',
        params: {
          start: i18n.formatTime(a.start ?? ''),
          end: i18n.formatTime(a.end ?? ''),
        },
        stepId: 'when', // adds a Change link back to that step
      },
    ],
  },
  draftTitle: a => a.program ?? '',
  publish: async a => {
    const saved = await api.createShift(a);
    return { message: { key: 'scheduling.newShift.done' }, recordId: saved.id };
  },
  whatsNext: () => [
    {
      id: 'share',
      labelKey: 'scheduling.newShift.next.share',
      icon: 'share',
      to: '/shifts/share',
    },
  ],
};

// In a page:
<Page title={t('scheduling.newShift.title')} width="measure">
  <Wizard
    definition={newShift}
    initialDraft={draft}
    onExit={() => navigate('/')}
  />
</Page>;
```

`src/demo/newShiftSchedule.tsx` is a complete example: skipped steps, choices from earlier
answers, plural review sentences, a preview card, and resuming a draft.

## Errors from Publish and Stop

A failed Publish shows "We could not publish this" and a failed Stop shows "We could not save
your work", unless an error mapper knows the error. A mapper takes the error and
`{ phase: 'publish' | 'save', answers }` and returns a catalog key, a target, or nothing:

```ts
errorKey: error =>
  error instanceof PwApiError && error.labelKey === 'PW_Error_Hrs_Hours_Too_High'
    ? { key: 'hours.error.hoursTooHigh', stepId: 'hours', field: 'hours' }
    : null,
```

A target can name the step to reopen (`stepId`) and the field the message belongs on (`field`);
the engine opens that step, shows the message on the field, and moves focus there. Without a
step, the message shows above the buttons. A target can also change answers before the next try
(`answers`, such as forgetting the Id of a record someone deleted) and say the saved draft is gone
(`forgetDraft`), so the next Stop saves a new one.

Mappers are asked in turn: the definition's `errorKey` (errors this wizard knows), the page's
`errorKey` prop on `<Wizard>` or option on `useWizard`, then the adapters' `errorKey` (errors every
wizard can meet, such as a deleted draft). A mapper that returns nothing or throws passes the error
on.

With no mapping, every answer is kept and:

- a failed Publish shows the catalog message for the service's label key (`labeledErrorKey`, for
  example `PW_Error_Stale_Record`) on the review step, or the general "could not publish" message
  when the error has no label the catalog knows. Raw error text never shows.
- a failed Stop shows the wizard's own draft message, `draftErrorKey(wizardKey)`: the catalog key
  `wizard.<wizardKey in camel case>.draftFailed` (`ownDraftKey`; for `shf-schedule-wizard`,
  `wizard.shfScheduleWizard.draftFailed`) when the wizard's labels have one, else the general
  `common.wizard.draftFailed`.

A problem on a field moves focus to the field (its message is read with it); a problem with the
whole step moves focus to the message.

## A step with its own content

A step can show content of its own above its fields, such as a preview of the shifts the answers
make. A step with content may leave out `questionKey` and `hintKey` and ask nothing: its name is
the heading, and the blue button goes on. `content` gets the answers, `setAnswer`, the step's problems, and the translator. A step may
have content and no fields (`fields: []`); its `validate` still runs on the blue button. Build the
content from `@/ui` parts so it works by keyboard and passes axe; buttons in it must not submit the
step (the `Button` default, `type="button"`, does not).

## Pieces

| Piece                                                         | What it does                                                                                                                                                                                   |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `WizardStep`                                                  | One question. `fields` (usually one; a few only when they answer one question together), `defaults`, `validate`, `skip`, `helpSlug`/`helpStep`.                                                |
| `FieldSpec.kind`                                              | `text`, `textarea`, `number`, `date`, `time`, `select`, `radioCards`, `checkbox`, `file`. Labels come from `labelKey` (Portwood fields) or `label` (an org's own field).                       |
| `OptionsSource`                                               | A fixed list or `(answers, i18n) => options` (may be async).                                                                                                                                   |
| `defaults`                                                    | Fills in the likeliest answers when a step first shows. Never overwrites an answer.                                                                                                            |
| `validate`                                                    | Problems beyond "required" and number limits (the engine checks those). Return `{ field?, key, params? }`; the engine shows each on its field, announces a summary, and focuses the first one. |
| `customFields`                                                | Adds a "More details" step for required fields the org added to the object (from the `customFields` adapter). It is left out when there are none.                                              |
| `review.sentences`                                            | Reads the answers back. Each is a catalog key, a plural (`pluralKey`, `count`), or org text (`text`).                                                                                          |
| `publish`                                                     | Runs on Publish. Throw to show the failure notice on the review step; the answers stay.                                                                                                        |
| `useWizard`                                                   | The engine without the default view, for a screen that needs a different layout. Prefer `Wizard`.                                                                                              |
| `buildSteps`, `visibleSteps`, `validateStep`, `applyDefaults` | The pure engine functions behind `useWizard`, for unit tests.                                                                                                                                  |

## Adapters

`Wizard` takes `adapters` or reads them from `WizardAdaptersContext` (the Console provides them).

```ts
interface WizardAdapters {
  drafts: DraftAdapter; // saveDraft, loadDraft, listDrafts, deleteDraft
  customFields: CustomFieldsAdapter; // getRequiredFields({ objectApiName, fieldSetName? })
}
```

Movement 0 ships `createMemoryDraftAdapter()` and `createStaticCustomFieldsAdapter(map)`;
`createMockWizardAdapters()` gives both for tests. The live draft and custom-field services
replace them in `src/console/services.ts` when their contracts land; wizards do not change.

## Tests every wizard gets

```ts
import { expectBlueButtonReachesPublish, expectKeyboardOnlyReachesPublish } from '@/wizard/testing';

it('reaches Publish with the blue button alone', async () => {
  const { visited } = await expectBlueButtonReachesPublish({
    render: () => renderWithProviders(<Wizard definition={newShift} adapters={createMockWizardAdapters()} />),
    answers: { 'custom-fields': { Grant_Number__c: 'G-100' } }, // only what no default fills
  });
  expect(visited.at(-1)).toBe('review');
});

it('works with the keyboard alone', async () => {
  await expectKeyboardOnlyReachesPublish({ render, answers: { when: { start: '09:00', end: '12:00' } } });
});
```

- **Blue button**: give only the required answers no default fills (by step id, then field
  name), press only the blue button, reach the done view. It fails when a step has more or
  fewer than one blue and one red button, when the blue button does not move on (with the
  problems the step shows), when the review is not last, or when an answer was never used.
- **Keyboard only**: focus must start on each step's question; Tab reaches each control and the
  blue button; arrows pick radio cards, Space ticks checkboxes, Enter presses the blue button.
- The step's `form` carries `data-pw-wizard-step` and `data-pw-state`; the done view carries
  `data-pw-wizard-done`. Playwright journeys can wait on the same attributes.
