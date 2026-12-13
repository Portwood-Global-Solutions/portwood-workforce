import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type {
  ApplicationDetail,
  ApplicationSummary,
  IntakeFormView,
  RecordResult,
  ReviewDecision,
} from '@/api/generated';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import { expectNoAxeViolations } from '@/test/axe';
import {
  applicationFixtures,
  contactFixtures,
  intakeFormFixtures,
} from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { ApplicationDetailScreen } from './ApplicationDetailScreen';
import { QUEUE_PAGE_SIZE } from './reviewModel';
import { ReviewQueueScreen } from './ReviewQueueScreen';
import { routes } from './route';
import { DecideScreen, PaperScreen } from './WizardPages';

const form = intakeFormFixtures[0]!;
const nameOf = (contactId: string) =>
  contactFixtures.find(c => c.Id === contactId)?.Name ??
  contactFixtures[0]!.Name;

/** Queue lines from the shared Application fixtures, waiting for a decision. */
function queue(count: number): ApplicationSummary[] {
  return Array.from({ length: count }, (_, index) => {
    const record = applicationFixtures[index % applicationFixtures.length]!;
    return {
      applicationId: `${record.Id.slice(0, 12)}${String(index).padStart(6, '0')}`,
      contactId: record.PW_Contact__c,
      contactName: nameOf(record.PW_Contact__c),
      formName: form.Name,
      status: 'Submitted',
      submittedOn: `2026-11-${String((index % 28) + 1).padStart(2, '0')}T15:00:00.000Z`,
      possibleDuplicates: index % 3,
      reviewerName: null,
    };
  });
}

const avaForm: IntakeFormView = {
  formId: form.Id,
  name: 'Volunteer With Us',
  slug: 'volunteer-with-us',
  programId: form.PW_Program__c,
  autoApprove: false,
  active: true,
  questions: [
    {
      questionId: 'a9YPW0000000001AAA',
      label: 'Your email',
      questionType: 'Email',
      required: true,
      sortOrder: 1,
      options: [],
      mapsToField: 'Email',
    },
    {
      questionId: 'a9YPW0000000002AAA',
      label: 'Why do you want to help?',
      questionType: 'Long Text',
      required: true,
      sortOrder: 2,
      options: [],
      mapsToField: null,
    },
    {
      questionId: 'a9YPW0000000003AAA',
      label: 'Days you can come',
      questionType: 'Multi-Select',
      required: false,
      sortOrder: 3,
      options: ['Monday', 'Saturday'],
      mapsToField: null,
    },
  ],
};

const ava = queue(1)[0]!;
const avaDetail: ApplicationDetail = {
  summary: { ...ava, contactName: 'Ava Reed' },
  answers: [
    {
      questionLabel: 'Why do you want to help?',
      value: 'I love to cook.',
      file: null,
    },
    { questionLabel: 'Days you can come', value: null, file: null },
  ],
  duplicates: [
    {
      contactId: ava.contactId,
      name: 'Ava Reed',
      email: 'ava.reed@example.org',
      matchReason: 'Same email',
      score: 100,
    },
  ],
};

const allSucceed = (decision: ReviewDecision): RecordResult[] =>
  decision.applicationIds.map(recordId => ({
    recordId,
    success: true,
    errorKey: null,
  }));

function setup(options: MockTransportOptions = {}, route = '/applications') {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Intake.listReviewQueue': () => queue(3),
      'Intake.getApplicationDetail': () => structuredClone(avaDetail),
      'Intake.decideApplications': ({ decision }) => allSucceed(decision),
      'Intake.listForms': () => [structuredClone(avaForm)],
      'Intake.submitPaperApplication': () => structuredClone(avaDetail),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  renderWithProviders(
    <ApiProvider transport={transport}>
      <Routes>
        <Route path="/applications" element={<ReviewQueueScreen />} />
        <Route path="/applications/decide" element={<DecideScreen />} />
        <Route path="/applications/paper" element={<PaperScreen />} />
        <Route
          path="/applications/:applicationId"
          element={<ApplicationDetailScreen />}
        />
      </Routes>
    </ApiProvider>,
    { route }
  );
  return { transport, user };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);
const rows = () => screen.getAllByRole('row').slice(1);
const ids3 = queue(3).map(a => a.applicationId);

describe('Review queue (INT-004)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <ApiProvider transport={transport}>
        <ReviewQueueScreen />
      </ApiProvider>
    );
    expect(
      screen.getByRole('heading', { level: 1, name: 'Applications' })
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(callsTo(transport, 'Intake.listReviewQueue')).toHaveLength(1)
    );
    expect(callsTo(transport, 'Intake.listReviewQueue')[0]?.input).toEqual({
      filter: {
        statuses: ['Submitted', 'In Review'],
        formId: null,
        programId: null,
        chapterId: null,
      },
    });
  });

  it('shows the waiting applications, oldest first, with status in words', async () => {
    setup();
    await screen.findAllByText('Sent');
    expect(rows()).toHaveLength(3);
    expect(
      within(rows()[0]!).getByText('November 1, 2026')
    ).toBeInTheDocument();
  });

  it('asks to pick first, then opens the decision with the picked ones', async () => {
    const { user } = setup();
    await screen.findAllByText('Sent');
    await user.click(screen.getByRole('button', { name: 'Approve' }));
    expect(
      screen.getByText('Pick at least one application first.')
    ).toBeInTheDocument();
    await user.click(
      screen.getByLabelText('Pick every application on this page')
    );
    expect(screen.getByText('3 picked')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Approve' }));
    expect(
      await screen.findByText('What is your decision?')
    ).toBeInTheDocument();
  });

  it('pages 200 applications, sorted by sent date, usable by keyboard', async () => {
    const { user } = setup({
      handlers: { 'Intake.listReviewQueue': () => queue(200).reverse() },
    });
    await screen.findByText('Page 1 of 8');
    expect(rows()).toHaveLength(QUEUE_PAGE_SIZE);
    screen.getByRole('button', { name: 'More' }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('shows a failed list in plain words', async () => {
    setup({ failures: { 'Intake.listReviewQueue': 'PW_Error_Validation' } });
    expect(
      await screen.findByText(
        'Something needs a fix. Check the answers marked in red.'
      )
    ).toBeInTheDocument();
  });

  it('opens one application with its answers and possible duplicates', async () => {
    const { transport } = setup({}, `/applications/${ava.applicationId}`);
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Application from Ava Reed',
      })
    ).toBeInTheDocument();
    expect(screen.getByText('I love to cook.')).toBeInTheDocument();
    expect(screen.getByText('No answer')).toBeInTheDocument();
    expect(screen.getByText('Same email')).toBeInTheDocument();
    expect(callsTo(transport, 'Intake.getApplicationDetail')[0]?.input).toEqual(
      {
        applicationId: ava.applicationId,
      }
    );
    await expectNoAxeViolations();
  });

  it('shows PW_Error_Not_Found for a missing application', async () => {
    setup(
      { failures: { 'Intake.getApplicationDetail': 'PW_Error_Not_Found' } },
      `/applications/${ava.applicationId}`
    );
    expect(
      await screen.findByText(
        "We couldn't find that. It may have been removed."
      )
    ).toBeInTheDocument();
  });

  it('registers its routes', () => {
    expect(routes.map(r => r.path)).toEqual([
      'applications',
      'applications/decide',
      'applications/paper',
      'applications/:applicationId',
    ]);
  });
});

describe('Decide on applications (INT-004)', () => {
  const decideRoute = `/applications/decide?ids=${ids3.join(',')}&outcome=Approved`;

  it('approves three with the blue button alone', async () => {
    let transport: ReturnType<typeof createMockTransport> | undefined;
    await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup({}, decideRoute).transport;
      },
    });
    expect(
      await screen.findByText('3 applications are done.')
    ).toBeInTheDocument();
    expect(callsTo(transport!, 'Intake.decideApplications')[0]?.input).toEqual({
      decision: {
        applicationIds: ids3,
        outcome: 'Approved',
        note: null,
        mergeIntoContactId: null,
      },
    });
  });

  it('works with the keyboard alone', async () => {
    await expectKeyboardOnlyReachesPublish({
      render: () => setup({}, decideRoute),
    });
  });

  it('needs a reason to decline', async () => {
    const { transport, user } = setup(
      {},
      `/applications/decide?ids=${ava.applicationId}&outcome=Declined`
    );
    await screen.findByText('What is your decision?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await screen.findByText('Why did you decide this?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText(
        'Say why you are declining. We use it to tell them kindly.'
      )
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Intake.decideApplications')).toHaveLength(0);
  });

  it('says why when an application could not change', async () => {
    await expectBlueButtonReachesPublish({
      render: () =>
        setup(
          {
            handlers: {
              'Intake.decideApplications': ({ decision }) =>
                decision.applicationIds.map(recordId => ({
                  recordId,
                  success: false,
                  errorKey: 'PW_Error_Int_Already_Decided',
                })),
            },
          },
          decideRoute
        ),
    });
    expect(
      await screen.findByText('Someone already decided this application.')
    ).toBeInTheDocument();
  });

  it('says nothing changed when the call fails with PW_Error_Too_Many', async () => {
    const { user } = setup(
      { failures: { 'Intake.decideApplications': 'PW_Error_Too_Many' } },
      decideRoute
    );
    await screen.findByText('What is your decision?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Next' }));
    await user.click(await screen.findByRole('button', { name: 'Publish' }));
    expect(
      await screen.findByText('We could not publish this', { exact: false })
    ).toBeInTheDocument();
  });
});

describe('Enter a paper application (INT-004)', () => {
  const required = {
    person: { firstName: 'Ava', lastName: 'Reed' },
    contact: { email: 'ava.reed@example.org' },
    'answer-a_a9YPW0000000002AAA': { a_a9YPW0000000002AAA: 'I love to cook.' },
  };

  it('saves it with the blue button and says it matched an existing person', async () => {
    let transport: ReturnType<typeof createMockTransport> | undefined;
    await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup({}, '/applications/paper').transport;
      },
      answers: required,
    });
    expect(
      await screen.findByText(
        'Saved. It matched Ava Reed, who is already in Salesforce.'
      )
    ).toBeInTheDocument();
    const input = callsTo(transport!, 'Intake.submitPaperApplication')[0]
      ?.input as {
      submission: {
        formSlug: string;
        email: string;
        answers: { questionId: string; value?: string | null }[];
      };
    };
    expect(input.submission.formSlug).toBe('volunteer-with-us');
    expect(input.submission.answers).toEqual([
      { questionId: 'a9YPW0000000001AAA', value: 'ava.reed@example.org' },
      { questionId: 'a9YPW0000000002AAA', value: 'I love to cook.' },
      { questionId: 'a9YPW0000000003AAA', value: null },
    ]);
  });

  it('says a new person was added when nobody matched', async () => {
    await expectBlueButtonReachesPublish({
      render: () =>
        setup(
          {
            handlers: {
              'Intake.submitPaperApplication': () => ({
                ...structuredClone(avaDetail),
                duplicates: [],
              }),
            },
          },
          '/applications/paper'
        ),
      answers: required,
    });
    expect(
      await screen.findByText('Saved. Ava Reed is new, so we added them.')
    ).toBeInTheDocument();
  });

  it('works with the keyboard alone', async () => {
    await expectKeyboardOnlyReachesPublish({
      render: () => setup({}, '/applications/paper'),
      answers: required,
    });
  });

  it('checks the email on the step', async () => {
    const { user } = setup({}, '/applications/paper');
    await screen.findByText('Which form did they fill in?');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.type(
      await screen.findByLabelText('First name', { exact: false }),
      'Ava'
    );
    await user.type(
      screen.getByLabelText('Last name', { exact: false }),
      'Reed'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.type(
      await screen.findByLabelText('Email', { exact: false }),
      'ava.reed'
    );
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(
      await screen.findByText('Type an email like name@example.org.')
    ).toBeInTheDocument();
  });

  it('says nothing was saved when the call fails with PW_Error_Int_Required_Answer', async () => {
    await expect(
      expectBlueButtonReachesPublish({
        render: () =>
          setup(
            {
              failures: {
                'Intake.submitPaperApplication': 'PW_Error_Int_Required_Answer',
              },
            },
            '/applications/paper'
          ),
        answers: required,
      })
    ).rejects.toThrow();
    expect(
      screen.getByText('We could not publish this', { exact: false })
    ).toBeInTheDocument();
  });
});
