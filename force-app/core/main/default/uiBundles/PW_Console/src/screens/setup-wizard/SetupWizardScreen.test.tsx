import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type SetupStatus,
  type StaffUserView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { SetupWizardScreen } from './SetupWizardScreen';
import { TEAM_PAGE_SIZE } from './TeamStep';
import { setupPageUrl } from './PortalCheck';
import {
  browserTimeZone,
  newAssignments,
  SETUP_WIZARD_ID,
  setupPublishError,
  timeZones,
} from './setupWizard';
import { setupErrorKey } from './setupAnswers';

const CARA = '005PW0000000000001';
const DEV = '005PW0000000000002';

/** The staff table's caption, which carries the number of staff users. */
function staffCaption(count: number): string {
  return en['setupScreen.team.caption'].replace('{count}', String(count));
}

function staff(overrides: Partial<StaffUserView>): StaffUserView {
  return sample('StaffUserView', {
    groups: [],
    ...overrides,
  }) as StaffUserView;
}

const TEAM = [
  staff({
    userId: CARA,
    name: 'Cara Diaz',
    email: 'cara@example.org',
    groups: ['PW_Coordinator'],
  }),
  staff({ userId: DEV, name: 'Dev Shah', email: 'dev@example.org' }),
];

function status(overrides: Partial<SetupStatus> = {}): SetupStatus {
  return {
    steps: [
      {
        stepKey: 'Portal',
        labelKey: 'setupWizard.step.portal',
        done: false,
        setupUrl: '/lightning/setup/NetworkSettings/home',
      },
    ],
    percentComplete: 0,
    identityMode: 'Small',
    ...overrides,
  };
}

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/setup'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Setup.getSetupStatus': () => status(),
      'Setup.listStaffUsers': () => TEAM,
      'Setup.saveOrgProfile': () => ({ deploymentId: '0Af1', pending: true }),
      'Setup.assignPermissions': ({ assignments }) =>
        assignments.map(a => ({ recordId: a.userId, success: true })),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<SetupWizardScreen client={client} />, {
    wizardAdapters,
    route,
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const next = () => screen.getByRole('button', { name: /^Next$/ });

const STEPS = [
  'organization',
  'signIn',
  'team',
  'portal',
  'sampleData',
  'review',
];

/** Waits until the wizard shows the given step. */
async function onStep(stepId: string) {
  await waitFor(() =>
    expect(
      document.querySelector(`[data-pw-wizard-step="${stepId}"]`)
    ).not.toBeNull()
  );
}

/** Presses Next until the wizard shows the given step. */
async function nextTo(
  user: ReturnType<typeof userEvent.setup>,
  stepId: string
) {
  const target = STEPS.indexOf(stepId);
  for (;;) {
    const shown = document
      .querySelector('[data-pw-wizard-step]')
      ?.getAttribute('data-pw-wizard-step');
    const at = STEPS.indexOf(shown ?? '');
    if (at >= target) break;
    await user.click(next());
    await onStep(STEPS[at + 1] ?? '');
  }
}

/** Types the name and moves to the given step, pressing only Next. */
async function goTo(
  user: ReturnType<typeof userEvent.setup>,
  stepsAfterOrganization: number
) {
  await user.type(
    await screen.findByLabelText(en['setupScreen.org.field']),
    'Riverside Food Bank'
  );
  await nextTo(user, STEPS[stepsAfterOrganization] ?? 'review');
}

describe('Set up Portwood (SET-004)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const client = createConsoleClient(createMockTransport());
    renderWithProviders(<SetupWizardScreen client={client} />, {
      wizardAdapters: createMockWizardAdapters(),
      route: '/setup',
    });
    expect(
      await screen.findByText(en['setupScreen.org.question'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('heading', { name: en['setupScreen.title'] })
    ).toBeInTheDocument();
  });

  it('passes the blue-button test with only the organization name, and saves through saveOrgProfile', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
      answers: { organization: { organizationName: 'Riverside Food Bank' } },
    });
    expect(visited).toEqual([
      'organization',
      'signIn',
      'team',
      'portal',
      'sampleData',
      'review',
    ]);
    expect(calls(transport, 'Setup.saveOrgProfile')[0]?.input).toEqual({
      input: {
        organizationName: 'Riverside Food Bank',
        identityMode: 'Small',
        timeZone: browserTimeZone(),
      },
    });
    expect(calls(transport, 'Setup.assignPermissions')).toHaveLength(0);
    expect(calls(transport, 'Setup.loadSampleData')).toHaveLength(0);
    expect(screen.getByText(en['setupScreen.done'])).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Start your first program/ })
    ).toHaveAttribute('href', '/programs/new');
    expect(
      screen.getByRole('link', { name: /Change Portwood settings/ })
    ).toHaveAttribute('href', '/settings');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: { organization: { organizationName: 'Riverside Food Bank' } },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('calls Setup.getSetupStatus and starts on the sign-in mode it answers', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      handlers: {
        'Setup.getSetupStatus': () => status({ identityMode: 'Large' }),
      },
    });
    await goTo(user, 1);
    expect(
      screen.getByRole('radio', { name: /Salesforce logins/ })
    ).toBeChecked();
    expect(calls(transport, 'Setup.getSetupStatus')).toHaveLength(1);
  });

  it('calls Setup.listStaffUsers and shows its answer on the Your team step; a pick goes to assignPermissions', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await goTo(user, 2);
    const table = screen.getByRole('table', {
      name: staffCaption(2),
    });
    const rows = within(table).getAllByRole('row').slice(1);
    expect(rows.map(row => row.textContent)).toEqual([
      expect.stringContaining('Cara Diaz'),
      expect.stringContaining('Dev Shah'),
    ]);
    expect(screen.getByLabelText(/Job for Cara Diaz/)).toHaveValue(
      'PW_Coordinator'
    );
    await user.selectOptions(
      screen.getByLabelText(/Job for Dev Shah/),
      'PW_Shift_Lead'
    );
    await nextTo(user, 'review');
    expect(
      screen.getByText('1 person gets a Portwood job: Dev Shah (Shift lead).')
    ).toBeInTheDocument();
    expect(
      screen.getByText(
        `Your organization is Riverside Food Bank, in the ${browserTimeZone()} time zone.`
      )
    ).toBeInTheDocument();
    expect(
      screen.getByText('Volunteers sign in with: Magic link.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await screen.findByText(en['setupScreen.done']);
    expect(calls(transport, 'Setup.assignPermissions')[0]?.input).toEqual({
      assignments: [{ userId: DEV, groupName: 'PW_Shift_Lead' }],
    });
    expect(calls(transport, 'Setup.listStaffUsers')).toHaveLength(1);
  });

  it('calls Setup.assignPermissions and says how many people could not get a job', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Setup.assignPermissions': () => [
          { recordId: DEV, success: false, errorKey: 'PW_Error_Not_Found' },
        ],
      },
    });
    await goTo(user, 2);
    await user.selectOptions(
      screen.getByLabelText(/Job for Dev Shah/),
      'PW_Event_Staff'
    );
    await nextTo(user, 'review');
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(
        'Setup is saved, but 1 person could not get a job. Try them again on Your team.'
      )
    ).toBeInTheDocument();
  });

  it('calls Setup.verifySetupStep and says what to fix, with the Setup page in a new tab', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      handlers: {
        'Setup.verifySetupStep': () => ({
          stepKey: 'Portal',
          passed: false,
          messageKey: 'setupWizard.check.portal',
        }),
      },
    });
    await goTo(user, 3);
    const link = screen.getByRole('link', { name: /Open the Setup page/ });
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute(
      'href',
      '/lightning/setup/NetworkSettings/home'
    );
    await user.click(screen.getByRole('button', { name: /Check it worked/ }));
    expect(
      await screen.findByText(en['setupWizard.check.portal'])
    ).toBeInTheDocument();
    expect(calls(transport, 'Setup.verifySetupStep')[0]?.input).toEqual({
      stepKey: 'Portal',
    });
    await expectNoAxeViolations();
  });

  it('says the portal is on when the check passes', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Setup.verifySetupStep': () => ({
          stepKey: 'Portal',
          passed: true,
          messageKey: 'setupWizard.check.passed',
        }),
      },
    });
    await goTo(user, 3);
    await user.click(screen.getByRole('button', { name: /Check it worked/ }));
    expect(
      await screen.findByText(en['setupScreen.portal.on'])
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: /Check it worked/ })
    ).not.toBeInTheDocument();
  });

  it('shows a failed check in plain words', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Setup.verifySetupStep': 'PW_Error_Validation' } });
    await goTo(user, 3);
    await user.click(screen.getByRole('button', { name: /Check it worked/ }));
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it('calls Setup.loadSampleData and shows how many records are coming', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      handlers: { 'Setup.loadSampleData': () => 500 },
    });
    await goTo(user, 4);
    await user.click(screen.getByRole('radio', { name: /Small, about 500/ }));
    await nextTo(user, 'review');
    expect(
      await screen.findByText('Sample data: Small, about 500 records.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(
        'Setup is saved. About 500 sample records are on the way.'
      )
    ).toBeInTheDocument();
    expect(calls(transport, 'Setup.loadSampleData')[0]?.input).toEqual({
      size: 'Small',
    });
  });

  it('shows the PW_Error_Set_Not_Admin message in plain words when setup cannot open', async () => {
    setup({ failures: { 'Setup.getSetupStatus': 'PW_Error_Set_Not_Admin' } });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['setup.error.notAdmin']
    );
  });

  it.each([
    ['PW_Error_Set_Not_Admin', 'setup.error.notAdmin'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows the %s message in plain words on the step when Finish fails with it',
    async (labelKey, messageKey) => {
      const user = userEvent.setup();
      setup({ failures: { 'Setup.saveOrgProfile': labelKey } });
      await goTo(user, 5);
      await user.click(screen.getByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
    }
  );

  it('shows the PW_Error_Too_Many message in plain words on the Your team step', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Setup.assignPermissions': 'PW_Error_Too_Many' } });
    await goTo(user, 2);
    await user.selectOptions(
      screen.getByLabelText(/Job for Dev Shah/),
      'PW_Admin'
    );
    await nextTo(user, 'review');
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText(en['shared.error.tooMany'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('table', { name: staffCaption(2) })
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Set_Draft_Gone message in plain words when Stop finds the draft gone', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    drafts.saveDraft = () =>
      Promise.reject(
        new PwApiError('PW_Error_Set_Draft_Gone', 'Setup.saveWizardDraft')
      );
    setup(
      {},
      createMockWizardAdapters({
        drafts,
        errorKey: () => ({ key: 'setup.error.draftGone', forgetDraft: true }),
      })
    );
    await goTo(user, 1);
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    expect(
      await screen.findByText(en['setup.error.draftGone'])
    ).toBeInTheDocument();
  });

  it('Stop saves a draft on the Sign-in step and reopening resumes it there', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const { view } = setup({}, adapters);
    await goTo(user, 1);
    expect(screen.getByRole('button', { name: /Back/ })).toHaveAttribute(
      'data-pw-action',
      'back'
    );
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(async () =>
      expect(await drafts.listDrafts(SETUP_WIZARD_ID)).toHaveLength(1)
    );
    const [saved] = await drafts.listDrafts(SETUP_WIZARD_ID);
    expect(saved).toMatchObject({
      stepId: 'signIn',
      title: 'Finish setting up Portwood',
      answers: { organizationName: 'Riverside Food Bank' },
    });
    view.unmount();

    setup({}, adapters, `/setup?draft=${saved?.draftId ?? ''}`);
    await onStep('signIn');
    await user.click(screen.getByRole('button', { name: /Back/ }));
    expect(
      await screen.findByLabelText(en['setupScreen.org.field'])
    ).toHaveValue('Riverside Food Bank');
  });

  it('shows 200 staff by name, a page at a time, reachable by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      staff({
        userId: `005PW${String(i).padStart(13, '0')}`,
        name: `Person ${String(i + 1).padStart(3, '0')}`,
      })
    );
    setup({ handlers: { 'Setup.listStaffUsers': () => many } });
    await goTo(user, 2);
    const table = screen.getByRole('table');
    const bodyRows = () => within(table).getAllByRole('row').slice(1);
    expect(bodyRows()).toHaveLength(TEAM_PAGE_SIZE);
    expect(bodyRows()[0]).toHaveTextContent('Person 001');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const later = screen.getByRole('button', { name: /Next page/ });
    later.focus();
    for (let page = 2; page <= 8; page++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(bodyRows().at(-1)).toHaveTextContent('Person 200');
    expect(later).toBeDisabled();
    await user.tab();
    await expectNoAxeViolations();
  });
});

describe('setup wizard helpers', () => {
  it('sends only the jobs a person does not hold yet', () => {
    expect(
      newAssignments(
        {
          [`job.${CARA}`]: 'PW_Coordinator',
          [`job.${DEV}`]: 'PW_Shift_Lead',
          'job.005PW0000000000009': 'PW_Admin',
        },
        TEAM
      )
    ).toEqual([{ userId: DEV, groupName: 'PW_Shift_Lead' }]);
    expect(newAssignments({ [`job.${DEV}`]: '' }, TEAM)).toEqual([]);
  });

  it('puts each service error on the step that fixes it', () => {
    expect(
      setupPublishError(new PwApiError('PW_Error_Validation', 'x'))
    ).toEqual({
      key: 'shared.error.validation',
      stepId: 'organization',
      field: 'organizationName',
    });
    expect(setupPublishError(new PwApiError('PW_Error_Too_Many', 'x'))).toEqual(
      { key: 'shared.error.tooMany', stepId: 'team' }
    );
    expect(setupPublishError(new Error('offline'))).toBeNull();
    expect(setupErrorKey(new PwApiError('PW_Error_Nope', 'x'))).toBe(
      'common.error.generic'
    );
  });

  it('keeps the chosen time zone in the list and opens Setup pages on the org', () => {
    expect(timeZones('Mars/Olympus')[0]).toBe('Mars/Olympus');
    expect(timeZones('UTC')).toContain('UTC');
    expect(
      setupPageUrl('/lightning/setup/x', 'https://acme.my.salesforce.com')
    ).toBe('https://acme.my.salesforce.com/lightning/setup/x');
    expect(setupPageUrl('https://elsewhere/x', 'https://acme')).toBe(
      'https://elsewhere/x'
    );
  });
});
