import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  createStaticCustomFieldsAdapter,
  type WizardAdapters,
} from './adapters';
import { Wizard } from './Wizard';
import type { Answers, WizardDefinition, WizardDraft } from './types';

type TestAnswers = Answers & {
  name?: string;
  size?: string;
  kind?: string;
  agree?: boolean;
};

function makeDefinition(
  overrides: Partial<WizardDefinition<TestAnswers>> = {}
): WizardDefinition<TestAnswers> {
  return {
    id: 'test-wizard',
    titleKey: 'common.demo.shift.title',
    steps: [
      {
        id: 'name',
        nameKey: 'common.demo.shift.program.name',
        questionKey: 'common.demo.shift.program.question',
        hintKey: 'common.demo.shift.program.hint',
        helpSlug: 'test-article',
        helpStep: 1,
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
            min: 1,
          },
        ],
        defaults: () => ({ size: '4' }),
      },
      {
        id: 'kind',
        nameKey: 'common.demo.shift.repeat.name',
        questionKey: 'common.demo.shift.repeat.question',
        hintKey: 'common.demo.shift.repeat.hint',
        helpSlug: 'test-article',
        skip: a => a.size === '1',
        fields: [
          {
            kind: 'radioCards',
            name: 'kind',
            label: 'Kind',
            required: true,
            options: [
              { value: 'weekly', labelKey: 'common.demo.shift.repeat.weekly' },
              { value: 'once', labelKey: 'common.demo.shift.repeat.once' },
            ],
          },
          { kind: 'checkbox', name: 'agree', label: 'Send a reminder' },
        ],
      },
    ],
    review: {
      helpSlug: 'test-article',
      sentences: a => [
        { text: `Group: ${a.name ?? ''}.`, stepId: 'name' },
        { text: `Size: ${a.size ?? ''}.` },
      ],
      preview: a => <p>Preview of {a.name}</p>,
    },
    publish: async () => ({
      message: { text: 'Saved the test group.' },
      recordId: 'rec-1',
    }),
    whatsNext: () => [
      {
        id: 'go-home',
        labelKey: 'common.demo.shift.next.share',
        icon: 'share',
        to: '/somewhere',
      },
      {
        id: 'do-it',
        labelKey: 'common.demo.shift.next.invite',
        icon: 'invite',
        onSelect: vi.fn(),
      },
    ],
    ...overrides,
  };
}

function renderWizard(
  definition = makeDefinition(),
  options: {
    adapters?: WizardAdapters;
    draft?: WizardDraft | null;
    onExit?: () => void;
  } = {}
) {
  const adapters = options.adapters ?? createMockWizardAdapters();
  renderWithProviders(
    <Wizard
      definition={definition}
      adapters={adapters}
      initialDraft={options.draft}
      onExit={options.onExit}
    />
  );
  return adapters;
}

const next = () =>
  screen.getByRole('button', { name: en['common.action.next'] });

describe('Wizard', () => {
  it('shows one question at a time with focus on it, and no Back on the first step', async () => {
    renderWizard();
    const question = await screen.findByRole('heading', {
      level: 2,
      name: en['common.demo.shift.program.question'],
    });
    await waitFor(() => expect(question).toHaveFocus());
    expect(
      screen.getByText(en['common.demo.shift.program.hint'])
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: en['common.action.back'] })
    ).not.toBeInTheDocument();
    expect(screen.getByText('Step 1 of 4')).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: en['common.help.link'] })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('announces problems on the step and puts focus on the field', async () => {
    const user = userEvent.setup();
    renderWizard();
    await screen.findByRole('textbox', { name: /Group name/ });
    await user.click(next());
    const alert = await screen.findByRole('alert');
    expect(
      within(alert).getByText(en['common.wizard.errors.summary.one'])
    ).toBeInTheDocument();
    const field = screen.getByRole('textbox', { name: /Group name/ });
    expect(field).toHaveAccessibleDescription(en['common.error.required']);
    await waitFor(() => expect(field).toHaveFocus());
    await user.type(field, 'Ann');
    expect(
      screen.queryByText(en['common.error.required'])
    ).not.toBeInTheDocument();
  });

  it('moves on with Next, keeps answers on Back, fills defaults, and skips steps by rule', async () => {
    const user = userEvent.setup();
    renderWizard();
    await user.type(
      await screen.findByRole('textbox', { name: /Group name/ }),
      'Ann'
    );
    await user.click(next());
    const size = await screen.findByRole('textbox', { name: /How many/ });
    expect(size).toHaveValue('4');
    await user.click(
      screen.getByRole('button', { name: en['common.action.back'] })
    );
    expect(
      await screen.findByRole('textbox', { name: /Group name/ })
    ).toHaveValue('Ann');
    await user.click(next());
    const sizeAgain = await screen.findByRole('textbox', { name: /How many/ });
    await user.clear(sizeAgain);
    await user.type(sizeAgain, '1');
    await user.click(next());
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: en['common.wizard.review.question'],
      })
    ).toBeInTheDocument();
    expect(screen.getByText('Step 3 of 3')).toBeInTheDocument();
  });

  it('reads answers back on the review, jumps to a step with Change, and publishes', async () => {
    const user = userEvent.setup();
    const onSelect = vi.fn();
    const definition = makeDefinition({
      whatsNext: () => [
        {
          id: 'link',
          labelKey: 'common.demo.shift.next.share',
          icon: 'share',
          to: '/somewhere',
        },
        {
          id: 'act',
          labelKey: 'common.demo.shift.next.invite',
          icon: 'invite',
          onSelect,
        },
      ],
    });
    renderWizard(definition, {
      draft: {
        draftId: 'd-1',
        wizardId: 'test-wizard',
        stepId: 'review',
        stepNumber: 4,
        title: 'Ann',
        answers: { name: 'Ann', size: '4', kind: 'weekly' },
      },
    });
    expect(await screen.findByText('Group: Ann.')).toBeInTheDocument();
    expect(screen.getByText('Preview of Ann')).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['common.action.change'] })
    );
    expect(
      await screen.findByRole('textbox', { name: /Group name/ })
    ).toHaveValue('Ann');
    await user.click(next());
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    await user.click(
      await screen.findByRole('radio', {
        name: en['common.demo.shift.repeat.once'],
      })
    );
    await user.click(screen.getByRole('checkbox', { name: /Send a reminder/ }));
    await user.click(next());
    await user.click(
      await screen.findByRole('button', { name: en['common.action.publish'] })
    );
    const done = await screen.findByRole('heading', {
      level: 2,
      name: en['common.wizard.published'],
    });
    await waitFor(() => expect(done).toHaveFocus());
    expect(screen.getByText('Saved the test group.')).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['common.demo.shift.next.share'] })
    ).toHaveAttribute('href', '/somewhere');
    await user.click(
      screen.getByRole('button', { name: en['common.demo.shift.next.invite'] })
    );
    expect(onSelect).toHaveBeenCalled();
    expect(
      screen.getByRole('link', { name: en['common.action.goHome'] })
    ).toHaveAttribute('href', '/');
  });

  it('keeps the review open and says so when Publish fails', async () => {
    const user = userEvent.setup();
    renderWizard(
      makeDefinition({
        publish: async () => Promise.reject(new Error('down')),
      }),
      {
        draft: {
          wizardId: 'test-wizard',
          stepId: 'review',
          stepNumber: 4,
          title: 'x',
          answers: { name: 'A', size: '2', kind: 'once' },
        },
      }
    );
    await user.click(
      await screen.findByRole('button', { name: en['common.action.publish'] })
    );
    expect(
      await screen.findByText(en['common.wizard.publishFailed'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: en['common.action.publish'] })
    ).toBeInTheDocument();
  });

  it('saves a draft on Stop and leaves', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const onExit = vi.fn();
    renderWizard(
      makeDefinition({ draftTitle: a => `Draft for ${a.name ?? ''}` }),
      {
        adapters: createMockWizardAdapters({ drafts }),
        onExit,
      }
    );
    await user.type(
      await screen.findByRole('textbox', { name: /Group name/ }),
      'Ann'
    );
    await user.click(next());
    await screen.findByRole('textbox', { name: /How many/ });
    const stop = screen.getByRole('button', { name: en['common.action.stop'] });
    expect(stop).toHaveAccessibleDescription(en['common.wizard.stopHint']);
    await user.click(stop);
    await waitFor(() =>
      expect(onExit).toHaveBeenCalledWith({
        reason: 'stopped',
        draftId: 'draft-1',
      })
    );
    const [saved] = await drafts.listDrafts('test-wizard');
    expect(saved).toMatchObject({
      stepId: 'size',
      stepNumber: 2,
      title: 'Draft for Ann',
      answers: { name: 'Ann', size: '4' },
    });
  });

  it('says so when a draft cannot be saved', async () => {
    const user = userEvent.setup();
    const drafts = {
      ...createMemoryDraftAdapter(),
      saveDraft: () => Promise.reject(new Error('down')),
    };
    renderWizard(makeDefinition(), {
      adapters: createMockWizardAdapters({ drafts }),
    });
    await screen.findByRole('textbox', { name: /Group name/ });
    await user.click(
      screen.getByRole('button', { name: en['common.action.stop'] })
    );
    expect(
      await screen.findByText(en['common.wizard.draftFailed'])
    ).toBeInTheDocument();
  });

  it('asks for the org required fields on a "More details" step', async () => {
    const user = userEvent.setup();
    const adapters = createMockWizardAdapters({
      customFields: createStaticCustomFieldsAdapter({
        PW_Shift__c: [
          { kind: 'text', name: 'Code__c', label: 'Code', required: true },
        ],
      }),
    });
    renderWizard(
      makeDefinition({
        customFields: {
          objectApiName: 'PW_Shift__c',
          helpSlug: 'test-article',
        },
      }),
      {
        adapters,
        draft: {
          wizardId: 'test-wizard',
          stepId: 'kind',
          stepNumber: 3,
          title: 'x',
          answers: { name: 'A', size: '2', kind: 'once' },
        },
      }
    );
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: en['common.wizard.customFields.question'],
      })
    ).toBeInTheDocument();
    await user.type(screen.getByRole('textbox', { name: /Code/ }), 'X1');
    await user.click(next());
    expect(await screen.findByText('Code: X1.')).toBeInTheDocument();
  });

  it('goes on without the extra step when the org fields cannot load', async () => {
    const adapters = createMockWizardAdapters({
      customFields: {
        getRequiredFields: () => Promise.reject(new Error('down')),
      },
    });
    renderWizard(
      makeDefinition({
        customFields: {
          objectApiName: 'PW_Shift__c',
          helpSlug: 'test-article',
        },
      }),
      { adapters }
    );
    expect(await screen.findByText('Step 1 of 4')).toBeInTheDocument();
  });

  it('says so when choices cannot load', async () => {
    const definition = makeDefinition();
    const kind = definition.steps[2];
    if (kind?.fields[0]?.kind === 'radioCards')
      kind.fields[0].options = () => Promise.reject(new Error('down'));
    renderWizard(definition, {
      draft: {
        wizardId: 'test-wizard',
        stepId: 'kind',
        stepNumber: 3,
        title: 'x',
        answers: { name: 'A', size: '2' },
      },
    });
    expect(
      await screen.findByText(en['common.error.generic'])
    ).toBeInTheDocument();
  });

  it('starts at the first step when a draft step no longer applies', async () => {
    renderWizard(makeDefinition(), {
      draft: {
        wizardId: 'test-wizard',
        stepId: 'kind',
        stepNumber: 3,
        title: 'x',
        answers: { name: 'A', size: '1' },
      },
    });
    expect(
      await screen.findByRole('textbox', { name: /Group name/ })
    ).toHaveValue('A');
  });

  it('needs adapters', () => {
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    expect(() => render(<Wizard definition={makeDefinition()} />)).toThrow();
    spy.mockRestore();
  });
});
