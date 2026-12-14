import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { Button } from '@/ui';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from './adapters';
import {
  buildSteps,
  draftErrorKey,
  labeledErrorKey,
  mapWizardError,
  ownDraftKey,
} from './engine';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from './testing';
import { Wizard } from './Wizard';
import type {
  Answers,
  WizardDefinition,
  WizardDraft,
  WizardErrorMapper,
} from './types';

type TestAnswers = Answers & {
  name?: string;
  size?: string;
  recordId?: string;
  picked?: string;
};

class LabeledError extends Error {
  constructor(readonly labelKey: string) {
    super(labelKey);
  }
}

const labelOf = (error: unknown) =>
  error instanceof LabeledError ? error.labelKey : '';

function makeDefinition(
  overrides: Partial<WizardDefinition<TestAnswers>> = {}
): WizardDefinition<TestAnswers> {
  return {
    id: 'errors-wizard',
    titleKey: 'common.demo.shift.title',
    steps: [
      {
        id: 'name',
        nameKey: 'common.demo.shift.program.name',
        questionKey: 'common.demo.shift.program.question',
        hintKey: 'common.demo.shift.program.hint',
        helpSlug: 'test-article',
        fields: [
          { kind: 'text', name: 'name', label: 'Group name', required: true },
        ],
      },
      {
        id: 'size',
        nameKey: 'common.demo.shift.people.name',
        questionKey: 'common.demo.shift.people.question',
        hintKey: 'common.demo.shift.people.hint',
        helpSlug: 'test-article',
        fields: [
          {
            kind: 'number',
            name: 'size',
            label: 'How many',
            required: true,
          },
        ],
      },
    ],
    review: {
      helpSlug: 'test-article',
      sentences: a => [{ text: `Group: ${a.name ?? ''}.`, stepId: 'name' }],
    },
    publish: async () => ({ message: { text: 'Saved the test group.' } }),
    ...overrides,
  };
}

const AT_REVIEW: WizardDraft = {
  draftId: 'draft-1',
  wizardId: 'errors-wizard',
  stepId: 'review',
  stepNumber: 3,
  title: 'x',
  answers: { name: 'Pantry', size: '30', recordId: 'gone-1' },
};

function renderWizard(
  definition: WizardDefinition<TestAnswers>,
  options: {
    adapters?: WizardAdapters;
    draft?: WizardDraft | null;
    errorKey?: WizardErrorMapper<TestAnswers>;
    onExit?: () => void;
  } = {}
) {
  const adapters = options.adapters ?? createMockWizardAdapters();
  renderWithProviders(
    <Wizard
      definition={definition}
      adapters={adapters}
      initialDraft={options.draft}
      errorKey={options.errorKey}
      onExit={options.onExit}
    />
  );
  return adapters;
}

const publishButton = () =>
  screen.findByRole('button', { name: en['common.action.publish'] });
const stopButton = () =>
  screen.getByRole('button', { name: en['common.action.stop'] });

describe('Wizard: labeled Publish and Stop errors (CON-003)', () => {
  it('reopens the step a mapper names and shows the message on its field, with focus there', async () => {
    const user = userEvent.setup();
    const publish = vi
      .fn()
      .mockRejectedValueOnce(new LabeledError('PW_Error_Too_Many'))
      .mockResolvedValue({ message: { text: 'Saved the test group.' } });
    renderWizard(
      makeDefinition({
        publish,
        errorKey: error =>
          labelOf(error) === 'PW_Error_Too_Many'
            ? { key: 'shared.error.tooMany', stepId: 'size', field: 'size' }
            : null,
      }),
      { draft: AT_REVIEW }
    );
    await user.click(await publishButton());
    const field = await screen.findByRole('textbox', { name: /How many/ });
    expect(await screen.findByText(en['shared.error.tooMany'])).toBeVisible();
    await waitFor(() => expect(field).toHaveFocus());
    expect(field).toHaveAttribute('aria-invalid', 'true');
    expect(screen.queryByText(en['common.wizard.publishFailed'])).toBeNull();

    // Fix it and go on: the blue button takes the person back to Publish.
    await user.clear(field);
    await user.type(field, '12');
    await user.click(
      screen.getByRole('button', { name: en['common.action.next'] })
    );
    await user.click(await publishButton());
    expect(
      await screen.findByText('Saved the test group.')
    ).toBeInTheDocument();
    expect(publish).toHaveBeenLastCalledWith(
      expect.objectContaining({ size: '12' }),
      { draftId: 'draft-1' }
    );
  });

  it('shows a step-wide message when the mapper names a step but no field on it', async () => {
    const user = userEvent.setup();
    renderWizard(
      makeDefinition({
        publish: () => Promise.reject(new LabeledError('PW_Error_Validation')),
        errorKey: () => ({
          key: 'shared.error.validation',
          stepId: 'name',
          field: 'not-on-this-step',
        }),
      }),
      { draft: AT_REVIEW }
    );
    await user.click(await publishButton());
    const step = await waitFor(() => {
      const form = document.querySelector<HTMLFormElement>(
        'form[data-pw-wizard-step="name"][data-pw-state="ready"]'
      );
      if (!form) throw new Error('not on the name step yet');
      return form;
    });
    expect(
      within(step).getByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    // A problem with the whole step: focus moves to the message itself.
    await waitFor(() => expect(within(step).getByRole('alert')).toHaveFocus());
  });

  it.each([
    ['PW_Error_Stale_Record', 'shared.error.staleRecord'],
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
  ] as const)(
    'with no mapping, shows %s in plain words on the review and keeps every answer',
    async (labelKey, messageKey) => {
      const user = userEvent.setup();
      const publish = vi.fn<WizardDefinition<TestAnswers>['publish']>(() =>
        Promise.reject(new LabeledError(labelKey))
      );
      renderWizard(makeDefinition({ publish }), { draft: AT_REVIEW });
      await user.click(await publishButton());
      const alert = await screen.findByText(en[messageKey]);
      expect(alert.textContent).not.toMatch(/PW_Error/);
      expect(screen.queryByText(en['common.wizard.publishFailed'])).toBeNull();
      expect(screen.getByText('Group: Pantry.')).toBeInTheDocument();
      expect(
        document.querySelector('form[data-pw-wizard-step]')
      ).toHaveAttribute('data-pw-wizard-step', 'review');
      await user.click(await publishButton());
      expect(publish.mock.calls[1]?.[0]).toMatchObject(AT_REVIEW.answers);
    }
  );

  it('finds the message for a label key, and none for errors without one', () => {
    expect(labeledErrorKey(new LabeledError('PW_Error_Stale_Record'))).toBe(
      'shared.error.staleRecord'
    );
    expect(
      labeledErrorKey(new LabeledError('PW_Error_Nobody_Knows'))
    ).toBeNull();
    expect(labeledErrorKey(new Error('down'))).toBeNull();
    expect(labeledErrorKey(null)).toBeNull();
  });

  it("says a draft could not be saved in the wizard's own words, else the general ones", async () => {
    expect(ownDraftKey('shf-schedule-wizard')).toBe(
      'wizard.shfScheduleWizard.draftFailed'
    );
    expect(
      draftErrorKey(
        'shf-schedule-wizard',
        key => key === 'wizard.shfScheduleWizard.draftFailed'
      )
    ).toBe('wizard.shfScheduleWizard.draftFailed');
    expect(draftErrorKey('errors-wizard')).toBe('common.wizard.draftFailed');

    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({
      drafts: {
        ...drafts,
        saveDraft: () =>
          Promise.reject(new LabeledError('PW_Error_Unexpected')),
      },
    });
    renderWizard(makeDefinition(), {
      adapters,
      draft: { ...AT_REVIEW, stepId: 'size', stepNumber: 2 },
    });
    const field = await screen.findByRole('textbox', { name: /How many/ });
    await user.click(stopButton());
    expect(
      await screen.findByText(en['common.wizard.draftFailed'])
    ).toBeInTheDocument();
    expect(field).toHaveValue('30');
  });

  it('keeps the review open with the labeled message when no step is named', async () => {
    const user = userEvent.setup();
    renderWizard(
      makeDefinition({
        publish: () => Promise.reject(new LabeledError('PW_Error_Not_Found')),
      }),
      {
        draft: AT_REVIEW,
        errorKey: () => 'shared.error.notFound',
      }
    );
    await user.click(await publishButton());
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    expect(await publishButton()).toBeInTheDocument();
  });

  it('changes answers the mapper names before the next try', async () => {
    const user = userEvent.setup();
    const publish = vi
      .fn()
      .mockRejectedValueOnce(new LabeledError('PW_Error_Not_Found'))
      .mockResolvedValue({ message: { text: 'Saved the test group.' } });
    renderWizard(
      makeDefinition({
        publish,
        errorKey: () => ({
          key: 'shared.error.notFound',
          answers: { recordId: undefined },
        }),
      }),
      { draft: AT_REVIEW }
    );
    await user.click(await publishButton());
    await screen.findByText(en['shared.error.notFound']);
    await user.click(await publishButton());
    await screen.findByText('Saved the test group.');
    expect(publish.mock.calls[1]?.[0]).toMatchObject({ recordId: undefined });
  });

  it('asks the wizard, then the page, then the app, and keeps the generic message for errors none knows', async () => {
    const user = userEvent.setup();
    const order: string[] = [];
    const adapters = createMockWizardAdapters({
      errorKey: () => {
        order.push('app');
        return null;
      },
    });
    renderWizard(
      makeDefinition({
        publish: () => Promise.reject(new Error('down')),
        errorKey: () => {
          order.push('wizard');
          return undefined;
        },
      }),
      {
        adapters,
        draft: AT_REVIEW,
        errorKey: () => {
          order.push('page');
          throw new Error('a broken mapper is skipped');
        },
      }
    );
    await user.click(await publishButton());
    expect(
      await screen.findByText(en['common.wizard.publishFailed'])
    ).toBeInTheDocument();
    expect(order).toEqual(['wizard', 'page', 'app']);
  });

  it('shows a gone draft in plain words on Stop, and the next Stop saves a new one', async () => {
    const user = userEvent.setup();
    const memory = createMemoryDraftAdapter();
    const saveDraft = vi
      .fn<WizardAdapters['drafts']['saveDraft']>()
      .mockRejectedValueOnce(new LabeledError('PW_Error_Set_Draft_Gone'))
      .mockImplementation(draft => memory.saveDraft(draft));
    const onExit = vi.fn();
    const adapters = createMockWizardAdapters({
      drafts: { ...memory, saveDraft },
      errorKey: (error, { phase }) =>
        phase === 'save' && labelOf(error) === 'PW_Error_Set_Draft_Gone'
          ? { key: 'setup.error.draftGone', forgetDraft: true }
          : null,
    });
    renderWizard(makeDefinition(), {
      adapters,
      draft: { ...AT_REVIEW, stepId: 'size', stepNumber: 2 },
      onExit,
    });
    await screen.findByRole('textbox', { name: /How many/ });
    await user.click(stopButton());
    expect(
      await screen.findByText(en['setup.error.draftGone'])
    ).toBeInTheDocument();
    expect(saveDraft.mock.calls[0]?.[0].draftId).toBe('draft-1');
    await user.click(stopButton());
    await waitFor(() => expect(onExit).toHaveBeenCalledTimes(1));
    expect(saveDraft.mock.calls[1]?.[0].draftId).toBeUndefined();
  });

  it('maps errors with plain functions too', () => {
    const context = { phase: 'publish' as const, answers: {} };
    expect(mapWizardError(new Error('x'), context, [])).toBeNull();
    expect(
      mapWizardError(new Error('x'), context, [
        undefined,
        () => 'shared.error.validation',
      ])
    ).toEqual({ key: 'shared.error.validation' });
  });
});

describe('Wizard: a step with its own content (CON-003)', () => {
  function contentDefinition(): WizardDefinition<TestAnswers> {
    return makeDefinition({
      steps: [
        {
          id: 'pick',
          nameKey: 'common.demo.shift.repeat.name',
          questionKey: 'common.demo.shift.repeat.question',
          hintKey: 'common.demo.shift.repeat.hint',
          helpSlug: 'test-article',
          fields: [],
          validate: a => (a.picked ? [] : [{ key: 'shared.error.validation' }]),
          content: ({ answers, setAnswer, issues }) => (
            <div>
              <p>Shifts this makes: {answers.picked ?? 'none yet'}.</p>
              <p>{issues.length} problems</p>
              <Button
                icon="check"
                label="Use the weekly plan"
                onClick={() => setAnswer('picked', 'weekly')}
              />
            </div>
          ),
        },
        ...makeDefinition().steps,
      ],
    });
  }

  it('shows the content above the fields, lets it set answers, and checks it like any step', async () => {
    const user = userEvent.setup();
    renderWizard(contentDefinition());
    expect(
      await screen.findByText('Shifts this makes: none yet.')
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['common.action.next'] })
    );
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(screen.getByText('1 problems')).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: 'Use the weekly plan' })
    );
    expect(screen.getByText('Shifts this makes: weekly.')).toBeInTheDocument();
    expect(document.querySelector('[data-pw-step-content]')).not.toBeNull();
  });

  it('has no axe violations on a content step', async () => {
    renderWizard(contentDefinition());
    await screen.findByText('Shifts this makes: none yet.');
    await expectNoAxeViolations(document.body);
  });

  it('works by keyboard alone through a content step', async () => {
    const user = userEvent.setup();
    renderWizard(contentDefinition());
    await screen.findByText('Shifts this makes: none yet.');
    const use = screen.getByRole('button', { name: 'Use the weekly plan' });
    let guard = 0;
    while (document.activeElement !== use && guard++ < 20) await user.tab();
    expect(use).toHaveFocus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Shifts this makes: weekly.')).toBeInTheDocument();
  });

  it('passes the blue-button and keyboard-only checks when a default fills the content step', async () => {
    const withDefault = (): WizardDefinition<TestAnswers> => {
      const definition = contentDefinition();
      return {
        ...definition,
        steps: definition.steps.map(step =>
          step.id === 'pick'
            ? { ...step, defaults: () => ({ picked: 'weekly' }) }
            : step
        ),
      };
    };
    const answers = { name: { name: 'Pantry' }, size: { size: '3' } };
    await expectBlueButtonReachesPublish({
      render: () => renderWizard(withDefault()),
      answers,
    });
    document.body.innerHTML = '';
    await expectKeyboardOnlyReachesPublish({
      render: () => renderWizard(withDefault()),
      answers,
    });
  });

  it('shows content in place of a question, with Back, the blue button, and Stop, and goes on without asking anything', async () => {
    const user = userEvent.setup();
    const base = makeDefinition();
    const definition: WizardDefinition<TestAnswers> = {
      ...base,
      steps: [
        base.steps[0]!,
        {
          id: 'preview',
          nameKey: 'common.demo.shift.repeat.name',
          helpSlug: 'test-article',
          fields: [],
          content: ({ answers }) => <p>Shifts for {answers.name}: 4</p>,
        },
        base.steps[1]!,
      ],
    };
    renderWizard(definition, {
      draft: { ...AT_REVIEW, stepId: 'preview', stepNumber: 2 },
    });
    expect(await screen.findByText('Shifts for Pantry: 4')).toBeInTheDocument();
    const form = document.querySelector<HTMLFormElement>(
      'form[data-pw-wizard-step="preview"]'
    )!;
    expect(
      within(form).getByRole('heading', {
        level: 2,
        name: en['common.demo.shift.repeat.name'],
      })
    ).toBeInTheDocument();
    expect(within(form).queryAllByRole('textbox')).toHaveLength(0);
    expect(
      within(form).getByRole('button', { name: en['common.action.back'] })
    ).toBeInTheDocument();
    expect(stopButton()).toBeInTheDocument();
    await expectNoAxeViolations(document.body);
    await user.click(
      within(form).getByRole('button', { name: en['common.action.next'] })
    );
    expect(
      await screen.findByRole('textbox', { name: /How many/ })
    ).toBeInTheDocument();
  });

  it('refuses a step with neither a question nor content', () => {
    const base = makeDefinition();
    const noQuestion = { ...base.steps[0]!, questionKey: undefined };
    expect(() => buildSteps({ ...base, steps: [noQuestion] }, [])).toThrow(
      /needs a question or content/
    );
  });
});
