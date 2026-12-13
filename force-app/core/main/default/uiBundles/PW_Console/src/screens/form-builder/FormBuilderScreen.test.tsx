import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type { IntakeFormDraft, IntakeFormView } from '@/api/generated';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { expectNoAxeViolations } from '@/test/axe';
import { intakeFormFixtures } from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import { createMockWizardAdapters } from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { FormBuilderScreen } from './FormBuilderScreen';
import { createFormBuilderWizard } from './formBuilderWizard';
import { FormsListScreen } from './FormsListScreen';
import { draftFrom, FORMS_PAGE_SIZE, slugFrom } from './formModel';
import { routes } from './route';

/** Forms from the shared Intake Form fixtures, as Intake.listForms answers. */
function formViews(count: number): IntakeFormView[] {
  return Array.from({ length: count }, (_, index) => {
    const record = intakeFormFixtures[index % intakeFormFixtures.length]!;
    return {
      formId: `${record.Id.slice(0, 12)}${String(index).padStart(6, '0')}`,
      name: `${intakeFormFixtures[0]!.Name} ${String(index).padStart(3, '0')}`,
      slug: `${record.PW_Url_Slug__c}-${index}`,
      programId: record.PW_Program__c,
      autoApprove: record.PW_Auto_Approve__c,
      active: index % 2 === 0,
      questions: [],
    };
  });
}

/** saveFormDraft echoes the draft with an id; publishForm turns it live. */
function saving(): MockTransportOptions['handlers'] {
  let saved: IntakeFormView | null = null;
  return {
    'Intake.saveFormDraft': ({ draft }: { draft: IntakeFormDraft }) => {
      saved = {
        ...draft,
        formId: 'a9XPW0000000099AAA',
        programId: draft.programId ?? null,
        active: false,
      };
      return saved;
    },
    'Intake.publishForm': () => ({ ...saved!, active: true }),
  };
}

function setup(
  options: MockTransportOptions = {},
  route = '/forms',
  wizardAdapters = createMockWizardAdapters()
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Intake.listForms': () => formViews(3),
      ...saving(),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  const view = renderWithProviders(
    <ApiProvider transport={transport}>
      <Routes>
        <Route path="/forms" element={<FormsListScreen />} />
        <Route path="/forms/new" element={<FormBuilderScreen />} />
      </Routes>
    </ApiProvider>,
    { route, wizardAdapters }
  );
  return { transport, user, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const savedDraft = (transport: ReturnType<typeof createMockTransport>) =>
  (
    callsTo(transport, 'Intake.saveFormDraft')[0]?.input as {
      draft: IntakeFormDraft;
    }
  ).draft;

const fiveQuestions = {
  name: { name: 'Spring Helpers' },
  'question-1': { q1Another: true },
  'question-2': {
    q2Label: 'Why do you want to help?',
    q2Type: 'Long Text',
    q2Required: true,
    q2Another: true,
  },
  'question-3': {
    q3Label: 'Your birthday',
    q3Type: 'Date',
    q3MapsTo: 'Birthdate',
    q3Another: true,
  },
  'question-4': {
    q4Label: 'Days you can come',
    q4Type: 'Multi-Select',
    q4Another: true,
  },
  'choices-4': { q4Choices: 'Monday\nSaturday' },
  'question-5': { q5Label: 'Your phone', q5Type: 'Phone', q5MapsTo: 'Phone' },
};

describe('Sign-up forms list (INT-003)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <ApiProvider transport={transport}>
        <FormsListScreen />
      </ApiProvider>
    );
    expect(
      screen.getByRole('heading', { level: 1, name: 'Sign-up forms' })
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(callsTo(transport, 'Intake.listForms')).toHaveLength(1)
    );
  });

  it('shows the forms from Intake.listForms, by name, with their status in words', async () => {
    setup();
    const first = await screen.findByText('General Volunteer Application 000');
    const row = first.closest('tr')!;
    expect(within(row).getByText('apply-1-0')).toBeInTheDocument();
    expect(within(row).getByText('Live')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'New form' })).toHaveAttribute(
      'href',
      '/forms/new'
    );
  });

  it('offers New form when there are no forms', async () => {
    setup({ handlers: { 'Intake.listForms': () => [] } });
    expect(
      await screen.findByText('You have no forms yet.')
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'New form' })).toBeInTheDocument();
  });

  it('pages 200 forms in a steady order, usable by keyboard', async () => {
    const { user } = setup({
      handlers: { 'Intake.listForms': () => formViews(200).reverse() },
    });
    await screen.findByText('Page 1 of 8');
    const rows = () => screen.getAllByRole('row').slice(1);
    expect(rows()).toHaveLength(FORMS_PAGE_SIZE);
    expect(within(rows()[0]!).getByText(/000$/)).toBeInTheDocument();
    screen.getByRole('button', { name: 'More' }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(within(rows()[0]!).getByText(/025$/)).toBeInTheDocument();
  });

  it('shows a failed list in plain words with Try again', async () => {
    setup({ failures: { 'Intake.listForms': 'PW_Error_Not_Found' } });
    expect(await screen.findByRole('alert')).not.toHaveTextContent('PW_Error');
    expect(
      screen.getByRole('button', { name: 'Try again' })
    ).toBeInTheDocument();
  });

  it('every control is reachable by keyboard and axe finds nothing', async () => {
    const { user } = setup();
    await screen.findByText('General Volunteer Application 000');
    await user.tab();
    expect(document.activeElement).not.toBe(document.body);
    await expectNoAxeViolations();
  });
});

describe('Build a sign-up form (INT-003)', () => {
  it('reaches Publish with the blue button alone and calls Intake.saveFormDraft', async () => {
    let transport: ReturnType<typeof createMockTransport> | undefined;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup({}, '/forms/new').transport;
      },
      answers: { name: { name: 'Spring Helpers' } },
    });
    expect(visited).toEqual(['name', 'address', 'question-1', 'review']);
    expect(
      await screen.findByText('Your form Spring Helpers is live.')
    ).toBeInTheDocument();
    expect(savedDraft(transport!)).toEqual({
      formId: null,
      name: 'Spring Helpers',
      slug: 'spring-helpers',
      programId: null,
      autoApprove: false,
      questions: [
        expect.objectContaining({
          label: 'Your email',
          questionType: 'Email',
          mapsToField: 'Email',
          required: true,
          sortOrder: 1,
        }),
      ],
    });
    expect(callsTo(transport!, 'Intake.publishForm')[0]?.input).toEqual({
      formId: 'a9XPW0000000099AAA',
    });
  });

  it('publishes a form with five questions in the order entered', async () => {
    let transport: ReturnType<typeof createMockTransport> | undefined;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup({}, '/forms/new').transport;
      },
      answers: fiveQuestions,
    });
    expect(visited).toContain('choices-4');
    const draft = savedDraft(transport!);
    expect(draft.questions.map(q => q.label)).toEqual([
      'Your email',
      'Why do you want to help?',
      'Your birthday',
      'Days you can come',
      'Your phone',
    ]);
    expect(draft.questions.map(q => q.sortOrder)).toEqual([1, 2, 3, 4, 5]);
    expect(draft.questions[3]?.options).toEqual(['Monday', 'Saturday']);
  });

  it('works with the keyboard alone', async () => {
    await expectKeyboardOnlyReachesPublish({
      render: () => setup({}, '/forms/new'),
      answers: { name: { name: 'Spring Helpers' } },
    });
  });

  it('lists every question on the review step', () => {
    const i18n = createTranslator('en');
    const answers = {
      name: 'Spring Helpers',
      slug: 'spring-helpers',
      q1Label: 'Your email',
      q1Type: 'Email',
      q1MapsTo: 'Email',
      q1Required: true,
      q1Another: true,
      q2Label: 'Why do you want to help?',
      q2Type: 'Long Text',
    };
    const lines = createFormBuilderWizard({} as never).review.sentences(
      answers,
      i18n
    );
    expect(lines.map(line => i18n.message(line))).toEqual([
      'The form Spring Helpers will be live at spring-helpers.',
      '1. Your email (Email, must answer)',
      '2. Why do you want to help? (Long text)',
    ]);
    expect(draftFrom(answers).questions).toHaveLength(2);
  });

  it('keeps a question mapped to email required, and says why', async () => {
    const { user } = setup({}, '/forms/new');
    await user.type(
      await screen.findByLabelText('Form name', { exact: false }),
      'Spring'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await screen.findByRole('textbox', { name: /Web address/ });
    await user.click(screen.getByRole('button', { name: 'Next' }));
    const required = await screen.findByLabelText('People must answer this');
    expect(
      screen.getByText(
        'Every form needs an email. Pick Email for one question.'
      )
    ).toBeInTheDocument();
    await user.click(required);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText(
        'Every form needs an email, so this answer must be required.'
      )
    ).toBeInTheDocument();
  });

  it('asks for a question that fills in Email', async () => {
    const { user } = setup({}, '/forms/new');
    await user.type(
      await screen.findByLabelText('Form name', { exact: false }),
      'Spring'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await screen.findByRole('textbox', { name: /Web address/ });
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.selectOptions(
      await screen.findByLabelText('Fills in this Contact field', {
        exact: false,
      }),
      ''
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText(
        'Every form needs a question that fills in Email. Add one.'
      )
    ).toBeInTheDocument();
  });

  it('refuses a web address with other characters, on the step', async () => {
    const { user } = setup({}, '/forms/new');
    await user.type(
      await screen.findByLabelText('Form name', { exact: false }),
      'Spring'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    const slug = await screen.findByRole('textbox', { name: /Web address/ });
    await user.clear(slug);
    await user.type(slug, 'Spring Helpers!');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText(
        'Use only small letters, numbers, and dashes between them.'
      )
    ).toBeInTheDocument();
  });

  it.each([
    'PW_Error_Validation',
    'PW_Error_Int_Slug_Taken',
    'PW_Error_Int_Bad_Field_Map',
  ])(
    'keeps the answers and says nothing went live when saveFormDraft fails with %s',
    async labelKey => {
      const { transport, user } = setup(
        { failures: { 'Intake.saveFormDraft': labelKey } },
        '/forms/new'
      );
      await user.type(
        await screen.findByLabelText('Form name', { exact: false }),
        'Spring'
      );
      for (let i = 0; i < 3; i++) {
        await user.click(await screen.findByRole('button', { name: 'Next' }));
      }
      await user.click(await screen.findByRole('button', { name: 'Publish' }));
      expect(
        await screen.findByText('We could not publish this', { exact: false })
      ).toBeInTheDocument();
      expect(callsTo(transport, 'Intake.publishForm')).toHaveLength(0);
    }
  );

  it('says nothing went live when publishForm fails with PW_Error_Not_Found', async () => {
    const { user } = setup(
      { failures: { 'Intake.publishForm': 'PW_Error_Not_Found' } },
      '/forms/new'
    );
    await user.type(
      await screen.findByLabelText('Form name', { exact: false }),
      'Spring'
    );
    for (let i = 0; i < 3; i++) {
      await user.click(await screen.findByRole('button', { name: 'Next' }));
    }
    await user.click(await screen.findByRole('button', { name: 'Publish' }));
    expect(
      await screen.findByText('We could not publish this', { exact: false })
    ).toBeInTheDocument();
  });

  it('Stop saves a draft and reopening resumes it', async () => {
    const adapters = createMockWizardAdapters();
    const { user, view } = setup({}, '/forms/new', adapters);
    await user.type(
      await screen.findByLabelText('Form name', { exact: false }),
      'Spring'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await screen.findByRole('textbox', { name: /Web address/ });
    expect(screen.getByRole('button', { name: 'Back' })).toHaveAttribute(
      'data-pw-action',
      'back'
    );
    await user.click(screen.getByRole('button', { name: 'Stop' }));
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Sign-up forms' })
    ).toBeInTheDocument();
    const [draft] = await adapters.drafts.listDrafts();
    expect(draft).toEqual(
      expect.objectContaining({
        wizardId: 'intake-form-builder',
        title: 'Spring',
      })
    );
    view.unmount();
    setup({}, `/forms/new?draft=${draft!.draftId}`, adapters);
    expect(
      await screen.findByRole('textbox', { name: /Web address/ })
    ).toHaveValue('spring');
  });

  it('suggests a web address from the name and registers its routes', () => {
    expect(slugFrom('Spring Helpers!')).toBe('spring-helpers');
    expect(slugFrom('Ayúdanos ahora')).toBe('ayudanos-ahora');
    expect(routes.map(r => r.path)).toEqual(['forms', 'forms/new']);
    expect(routes[1]?.wizardIds).toEqual(['intake-form-builder']);
  });
});
