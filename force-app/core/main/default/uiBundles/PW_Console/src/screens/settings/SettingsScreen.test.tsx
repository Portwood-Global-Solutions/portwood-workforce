import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type SettingsView,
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
import { SettingsScreen } from './SettingsScreen';
import {
  changedFeatures,
  featuresNow,
  SETTINGS_WIZARD_ID,
  settingChanges,
  settingsPublishError,
} from './settingsWizard';

const SNIPPET = '<iframe src="https://riverside.my.site.com/"></iframe>';

function settings(overrides: Partial<SettingsView> = {}): SettingsView {
  return sample('SettingsView', {
    hoursApprovalMode: 'Automatic',
    waitlistEnabled: true,
    smallGroupThreshold: 10,
    firstReminderHours: 48,
    secondReminderHours: 3,
    features: [
      { featureKey: 'events', enabled: false },
      { featureKey: 'chapters', enabled: true },
    ],
    ...overrides,
  }) as SettingsView;
}

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/settings'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Setup.getSettings': () => settings(),
      'Setup.buildEmbedSnippet': () => SNIPPET,
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<SettingsScreen client={client} />, {
    wizardAdapters,
    route,
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const STEPS = ['features', 'hours', 'groups', 'reminders', 'website', 'review'];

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
  await waitFor(() =>
    expect(document.querySelector('[data-pw-wizard-step]')).not.toBeNull()
  );
  for (;;) {
    const shown = document
      .querySelector('[data-pw-wizard-step]')
      ?.getAttribute('data-pw-wizard-step');
    const at = STEPS.indexOf(shown ?? '');
    if (at >= STEPS.indexOf(stepId)) break;
    await user.click(screen.getByRole('button', { name: /^Next$/ }));
    await onStep(STEPS[at + 1] ?? '');
  }
}

async function save(user: ReturnType<typeof userEvent.setup>) {
  await nextTo(user, 'review');
  await user.click(screen.getByRole('button', { name: /Publish/ }));
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe('Settings (SET-005)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const client = createConsoleClient(createMockTransport());
    renderWithProviders(<SettingsScreen client={client} />, {
      wizardAdapters: createMockWizardAdapters(),
      route: '/settings',
    });
    expect(
      await screen.findByText(en['settingsScreen.features.question'])
    ).toBeInTheDocument();
  });

  it('passes the blue-button test changing nothing, and Save calls saveSettings', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
    });
    expect(visited).toEqual(STEPS);
    expect(calls(transport, 'Setup.saveSettings')[0]?.input).toEqual({
      changes: [
        { settingKey: 'hoursApprovalMode', value: 'Automatic' },
        { settingKey: 'smallGroupThreshold', value: '10' },
        { settingKey: 'firstReminderHours', value: '48' },
        { settingKey: 'secondReminderHours', value: '3' },
      ],
    });
    expect(calls(transport, 'Setup.setFeatures')).toHaveLength(0);
    expect(screen.getByText(en['settingsScreen.done'])).toBeInTheDocument();
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('calls Setup.getSettings and starts from its answer', async () => {
    const { transport } = setup();
    expect(
      await screen.findByRole('checkbox', { name: /^Chapters/ })
    ).toBeChecked();
    expect(screen.getByRole('checkbox', { name: /^Events/ })).not.toBeChecked();
    expect(screen.getByRole('checkbox', { name: /^Waitlists/ })).toBeChecked();
    expect(calls(transport, 'Setup.getSettings')).toHaveLength(1);
  });

  it('calls Setup.setFeatures with only the part turned on, after reading "Events: on" back', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await user.click(await screen.findByRole('checkbox', { name: /^Events/ }));
    await nextTo(user, 'review');
    expect(screen.getByText('Events: on.')).toBeInTheDocument();
    expect(screen.getByText('Chapters: on.')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await screen.findByText(en['settingsScreen.done']);
    expect(calls(transport, 'Setup.setFeatures')[0]?.input).toEqual({
      toggles: [{ featureKey: 'events', enabled: true }],
    });
  });

  it('calls Setup.saveSettings with Coordinator after reading it back', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await nextTo(user, 'hours');
    await user.click(screen.getByRole('radio', { name: /Coordinator/ }));
    await nextTo(user, 'review');
    expect(screen.getByText('Coordinator approves hours.')).toBeInTheDocument();
    expect(
      screen.getByText('Groups of 10 or fewer sign up on their own.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('Reminders go 48 and 3 hours before a shift.')
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    await screen.findByText(en['settingsScreen.done']);
    expect(calls(transport, 'Setup.saveSettings')[0]?.input).toMatchObject({
      changes: expect.arrayContaining([
        { settingKey: 'hoursApprovalMode', value: 'Coordinator' },
      ]),
    });
  });

  it('reads back one reminder when the second is 0', async () => {
    const user = userEvent.setup();
    setup({
      handlers: {
        'Setup.getSettings': () => settings({ secondReminderHours: 0 }),
      },
    });
    await nextTo(user, 'review');
    expect(
      screen.getByText('One reminder goes 48 hours before a shift.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('Hours count right away, with no approval.')
    ).toBeInTheDocument();
  });

  it('calls Setup.buildEmbedSnippet, copies the code, and says what to do next', async () => {
    const user = userEvent.setup();
    const writeText = vi
      .spyOn(navigator.clipboard, 'writeText')
      .mockResolvedValue();
    const { transport } = setup();
    await nextTo(user, 'website');
    expect(await screen.findByText(SNIPPET)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^Copy/ }));
    expect(writeText).toHaveBeenCalledWith(SNIPPET);
    expect(
      await screen.findByText(en['settingsScreen.website.copied'])
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['settingsScreen.website.allow'])
    ).toBeInTheDocument();
    await user.click(screen.getByRole('radio', { name: /A script/ }));
    await waitFor(() =>
      expect(calls(transport, 'Setup.buildEmbedSnippet')).toEqual([
        { key: 'Setup.buildEmbedSnippet', input: { kind: 'Frame' } },
        { key: 'Setup.buildEmbedSnippet', input: { kind: 'Script' } },
      ])
    );
    await expectNoAxeViolations();
  });

  it('shows the PW_Error_Set_Site_Missing message on the website step, with no Copy button', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'Setup.buildEmbedSnippet': 'PW_Error_Set_Site_Missing' },
    });
    await nextTo(user, 'website');
    expect(
      await screen.findByText(en['setup.error.siteMissing'])
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: /^Copy/ })
    ).not.toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Set_Not_Admin', 'setup.error.notAdmin'],
    ['PW_Error_Set_Unknown_Setting', 'setup.error.unknownSetting'],
    ['PW_Error_Set_Bad_Value', 'setup.error.badValue'],
  ] as const)(
    'shows the %s message in plain words on the step when Save fails with it',
    async (labelKey, messageKey) => {
      const user = userEvent.setup();
      setup({ failures: { 'Setup.saveSettings': labelKey } });
      await save(user);
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
    }
  );

  it('shows the PW_Error_Set_Not_Admin message when Settings cannot open', async () => {
    setup({ failures: { 'Setup.getSettings': 'PW_Error_Set_Not_Admin' } });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['setup.error.notAdmin']
    );
  });

  it('Stop keeps the changes as a draft without saving settings, and reopening resumes it', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const { transport, view } = setup({}, adapters);
    await nextTo(user, 'groups');
    const size = screen.getByLabelText(en['settingsScreen.groups.field']);
    await user.clear(size);
    await user.type(size, '12');
    await nextTo(user, 'reminders');
    expect(screen.getByRole('button', { name: /Back/ })).toHaveAttribute(
      'data-pw-action',
      'back'
    );
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(async () =>
      expect(await drafts.listDrafts(SETTINGS_WIZARD_ID)).toHaveLength(1)
    );
    const [saved] = await drafts.listDrafts(SETTINGS_WIZARD_ID);
    expect(saved).toMatchObject({
      stepId: 'reminders',
      title: 'Finish changing Portwood settings',
      answers: { smallGroupThreshold: '12' },
    });
    expect(calls(transport, 'Setup.saveSettings')).toHaveLength(0);
    view.unmount();

    setup({}, adapters, `/settings?draft=${saved?.draftId ?? ''}`);
    await onStep('reminders');
    await user.click(screen.getByRole('button', { name: /Back/ }));
    expect(
      await screen.findByLabelText(en['settingsScreen.groups.field'])
    ).toHaveValue('12');
  });
});

describe('settings helpers', () => {
  it('sends only the parts that changed', () => {
    const now = settings();
    expect(featuresNow(now)).toMatchObject({
      waitlist: true,
      events: false,
      chapters: true,
    });
    expect(
      changedFeatures(
        {
          'feature.events': true,
          'feature.chapters': true,
          'feature.waitlist': true,
        },
        now
      )
    ).toEqual([{ featureKey: 'events', enabled: true }]);
    expect(settingChanges({})).toContainEqual({
      settingKey: 'smallGroupThreshold',
      value: '',
    });
  });

  it('puts a service error on the review step in plain words', () => {
    expect(
      settingsPublishError(new PwApiError('PW_Error_Set_Bad_Value', 'x'))
    ).toEqual({ key: 'setup.error.badValue' });
    expect(
      settingsPublishError(new PwApiError('PW_Error_Mystery', 'x'))
    ).toEqual({ key: 'common.error.generic' });
    expect(settingsPublishError(new Error('offline'))).toBeNull();
  });
});
