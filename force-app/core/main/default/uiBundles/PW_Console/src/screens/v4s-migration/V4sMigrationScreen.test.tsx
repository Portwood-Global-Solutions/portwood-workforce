import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type ImportPreview,
  type V4sDetection,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { V4sMigrationScreen } from './V4sMigrationScreen';
import { V4S_WIZARD_ID, startError } from './v4sMigration';

const BATCH_ID = 'a0PPW0000000000401';

const installed = sample('V4sDetection', {
  installed: true,
  jobs: 4,
  shifts: 30,
  hours: 120,
  volunteers: 18,
}) as V4sDetection;

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/v4s-migration'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Import.detectV4s': () => installed,
      'Import.stageV4sMigration': () =>
        sample('ImportPreview', {
          batchId: BATCH_ID,
          kind: 'Volunteers for Salesforce',
          status: 'Draft',
          rowCount: 154,
        }) as ImportPreview,
      ...options.handlers,
    },
  });
  renderWithProviders(
    <V4sMigrationScreen client={createConsoleClient(transport)} />,
    { wizardAdapters, route }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const blue = (name: string) => screen.getByRole('button', { name });

async function toReview(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', { name: en['common.action.next'] })
  );
  await user.click(
    await screen.findByRole('checkbox', {
      name: en['v4sMigration.pause.field'],
    })
  );
  await user.click(blue(en['common.action.next']));
  await screen.findByRole('button', { name: en['common.action.publish'] });
}

describe('Move from Volunteers for Salesforce (MIG-004)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <V4sMigrationScreen
        client={createConsoleClient(createMockTransport())}
      />,
      { route: '/v4s-migration' }
    );
    expect(
      await screen.findByRole('heading', {
        name: en['v4sMigration.found.question'],
      })
    ).toBeInTheDocument();
  });

  it('calls Import.detectV4s and shows 4 jobs, 30 shifts, and 120 hours to move', async () => {
    const transport = setup();
    await screen.findByRole('heading', {
      name: en['v4sMigration.found.question'],
    });
    expect(calls(transport, 'Import.detectV4s')).toHaveLength(1);
    for (const [label, value] of [
      [en['v4sMigration.found.jobs'], '4'],
      [en['v4sMigration.found.shifts'], '30'],
      [en['v4sMigration.found.hours'], '120'],
    ] as const) {
      const tile = screen.getByText(label).closest('div');
      expect(tile).not.toBeNull();
      expect(within(tile as HTMLElement).getByText(value)).toBeInTheDocument();
    }
  });

  it('tells an org without V4S there is nothing to move, with no Start', async () => {
    setup({
      handlers: {
        'Import.detectV4s': () => ({
          ...installed,
          installed: false,
          jobs: 0,
          shifts: 0,
          hours: 0,
          volunteers: 0,
        }),
      },
    });
    expect(
      await screen.findByText(en['v4sMigration.none.title'])
    ).toBeInTheDocument();
    expect(screen.getByText(en['import.error.noV4s'])).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['v4sMigration.none.action'] })
    ).toHaveAttribute('href', expect.stringContaining('import'));
    expect(
      screen.queryByRole('button', { name: en['common.action.publish'] })
    ).toBeNull();
    expect(
      screen.queryByRole('button', { name: en['common.action.next'] })
    ).toBeNull();
  });

  it('passes the blue-button test and stages through Import.stageV4sMigration', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup();
      },
      answers: { pause: { paused: true } },
    });
    expect(visited).toEqual(['found', 'pause', 'review']);
    expect(calls(transport, 'Import.stageV4sMigration')).toHaveLength(1);
    expect(
      screen.getByText('Staged 154 rows. Check them, then import.')
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test with no axe violations', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: { pause: { paused: true } },
    });
    expect(visited.at(-1)).toBe('review');
    await expectNoAxeViolations();
  });

  it('refuses to go on until someone says V4S is paused', async () => {
    const user = userEvent.setup();
    setup();
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    await screen.findByRole('checkbox', {
      name: en['v4sMigration.pause.field'],
    });
    await user.click(blue(en['common.action.next']));
    expect(
      await screen.findAllByText(en['common.error.required'])
    ).not.toHaveLength(0);
  });

  it('saves a draft on Stop and resumes on the same step; Back is a link', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    setup({}, { ...createMockWizardAdapters(), drafts });
    await user.click(
      await screen.findByRole('button', { name: en['common.action.next'] })
    );
    await screen.findByRole('checkbox', {
      name: en['v4sMigration.pause.field'],
    });
    expect(blue(en['common.action.back'])).toHaveClass('pw-link-button');
    await user.click(blue(en['common.action.stop']));
    const [saved] = await waitFor(async () => {
      const list = await drafts.listDrafts(V4S_WIZARD_ID);
      expect(list).toHaveLength(1);
      return list;
    });
    expect(saved?.stepId).toBe('pause');
  });

  it('resumes a saved draft on the step where it stopped', async () => {
    const drafts = createMemoryDraftAdapter();
    const { draftId } = await drafts.saveDraft({
      wizardId: V4S_WIZARD_ID,
      stepId: 'pause',
      stepNumber: 2,
      title: en['v4sMigration.menu.title'],
      answers: {},
    });
    setup(
      {},
      { ...createMockWizardAdapters(), drafts },
      `/v4s-migration?draft=${draftId}`
    );
    expect(
      await screen.findByRole('heading', {
        name: en['v4sMigration.pause.question'],
      })
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Mig_No_V4s in plain words when Start fails with it', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Import.stageV4sMigration': 'PW_Error_Mig_No_V4s' } });
    await toReview(user);
    await user.click(blue(en['common.action.publish']));
    expect(
      await screen.findAllByText(en['import.error.noV4s'])
    ).not.toHaveLength(0);
    expect(
      screen.getByRole('heading', { name: en['v4sMigration.found.question'] })
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Too_Many in plain words on the review', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Import.stageV4sMigration': 'PW_Error_Too_Many' } });
    await toReview(user);
    await user.click(blue(en['common.action.publish']));
    expect(
      await screen.findAllByText(en['shared.error.tooMany'])
    ).not.toHaveLength(0);
  });

  it('leaves errors that are not service answers to the engine', () => {
    expect(startError(new Error('x'))).toBeNull();
  });
});
