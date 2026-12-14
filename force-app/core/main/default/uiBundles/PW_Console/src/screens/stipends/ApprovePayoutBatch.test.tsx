import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type PayoutBatchDetail,
  type PayoutBatchView,
  type PayoutLine,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderRoutes } from '@/test/render';
import { PayoutBatchesScreen } from './PayoutBatchesScreen';
import { PayoutBatchScreen } from './PayoutBatchScreen';
import { BATCHES_ROUTE, batchRoute } from './stipends';

const BATCH_ID = 'a0B000000000005AAA';

function view(overrides: Partial<PayoutBatchView> = {}): PayoutBatchView {
  return sample('PayoutBatchView', {
    batchId: BATCH_ID,
    range: { startDate: '2027-02-01', endDate: '2027-02-28' },
    payouts: 2,
    total: 50,
    overYearLimit: 1,
    status: 'Draft',
    ...overrides,
  }) as PayoutBatchView;
}

function line(n: number, overYearLimit = false): PayoutLine {
  return sample('PayoutLine', {
    payoutId: `a0Q${String(n).padStart(12, '0')}AAA`,
    contactName: `Person ${n}`,
    amount: 25,
    hours: 2,
    status: 'Pending',
    overYearLimit,
  }) as PayoutLine;
}

const AVA = { ...line(1), contactName: 'Ava Reed' };
const BEN = { ...line(2, true), contactName: 'Ben Ortiz' };

/** A batch of the given payouts, served 200 a page as getPayoutBatch serves them. */
function batchOf(
  lines: PayoutLine[],
  extra: Partial<PayoutBatchDetail> = {}
): MockTransportOptions['handlers'] {
  const held = lines.filter(row => row.overYearLimit);
  return {
    'ProviderSlots.getPayoutBatch': ({ afterPayoutId, filter }) => {
      const rows = filter === 'Over Limit' ? held : lines;
      const start = afterPayoutId
        ? rows.findIndex(row => row.payoutId === afterPayoutId) + 1
        : 0;
      const page = rows.slice(start, start + 200);
      return {
        batch: view({
          payouts: lines.length,
          total: lines.length * 25,
          overYearLimit: held.length,
        }),
        approvalNote: null,
        approvedByName: null,
        approvedOn: null,
        canManage: true,
        payouts: page,
        nextPayoutId:
          start + 200 < rows.length
            ? (page[page.length - 1]?.payoutId ?? null)
            : null,
        ...extra,
      };
    },
    'ProviderSlots.approvePayoutBatch': () => view({ status: 'Approved' }),
  };
}

function show(
  options: MockTransportOptions = {},
  route = batchRoute(BATCH_ID)
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      ...batchOf([AVA, BEN]),
      'ProviderSlots.listPayoutBatches': () => [
        view(),
        view({
          batchId: 'a0B000000000004AAA',
          range: { startDate: '2027-01-01', endDate: '2027-01-31' },
          status: 'Completed',
        }),
      ],
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  renderRoutes(
    [
      {
        path: '/stipends/batches',
        element: <PayoutBatchesScreen client={client} />,
      },
      {
        path: '/stipends/batch/:batchId',
        element: <PayoutBatchScreen client={client} />,
      },
    ],
    { route }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const approveButton = () =>
  screen.findByRole('button', { name: en['stipendsScreen.batch.approve'] });

describe('Approve a payout batch (PRV-018)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    show({ handlers: {} }, batchRoute(BATCH_ID));
    expect(
      await screen.findByRole('table', { name: /Payouts/ })
    ).toBeInTheDocument();
  });

  it('lists batches, Draft first by default, and opens one with getPayoutBatch', async () => {
    const user = userEvent.setup();
    const transport = show({}, BATCHES_ROUTE);
    const table = await screen.findByRole('table', {
      name: en['stipendsScreen.batches.caption'],
    });
    expect(
      calls(transport, 'ProviderSlots.listPayoutBatches')[0]?.input
    ).toEqual({
      statuses: ['Draft'],
    });
    expect(
      within(table).getByText(en['stipendsScreen.batchStatus.draft'])
    ).toBeInTheDocument();
    await user.selectOptions(
      screen.getByLabelText(
        new RegExp(`^${en['stipendsScreen.batches.show']}`)
      ),
      'all'
    );
    await waitFor(() =>
      expect(
        calls(transport, 'ProviderSlots.listPayoutBatches')[1]?.input
      ).toEqual({
        statuses: [],
      })
    );
    await user.click(
      within(table).getByRole('link', {
        name: 'February 1, 2027 to February 28, 2027',
      })
    );
    expect(await approveButton()).toBeInTheDocument();
    expect(calls(transport, 'ProviderSlots.getPayoutBatch')[0]?.input).toEqual({
      batchId: BATCH_ID,
    });
  });

  it('shows Approve only when canManage is true', async () => {
    show({ handlers: batchOf([AVA, BEN], { canManage: false }) });
    await screen.findByRole('table', { name: /Payouts/ });
    expect(
      screen.queryByRole('button', { name: en['stipendsScreen.batch.approve'] })
    ).toBeNull();
  });

  it('marks a payout over the yearly limit in words and holds it by default', async () => {
    const user = userEvent.setup();
    const transport = show();
    const held = await screen.findByRole('table', {
      name: /Over the yearly limit \(1\)/,
    });
    expect(within(held).getByText('Ben Ortiz')).toBeInTheDocument();
    expect(
      within(held).getByText(en['stipendsScreen.batch.held'])
    ).toBeInTheDocument();
    await user.click(await approveButton());
    const dialog = await screen.findByRole('dialog');
    expect(
      within(dialog).getByText(
        'Send 1 payout for 25.00 now? You cannot undo this.'
      )
    ).toBeInTheDocument();
    await user.click(
      within(dialog).getByRole('button', {
        name: en['stipendsScreen.batch.confirmYes'],
      })
    );
    expect(
      await screen.findByText(en['stipendsScreen.batch.approved'])
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['stipendsScreen.batchStatus.approved'])
    ).toBeInTheDocument();
    const approvals = calls(transport, 'ProviderSlots.approvePayoutBatch');
    expect(approvals).toHaveLength(1);
    expect(approvals[0]?.input).toEqual({
      batchId: BATCH_ID,
      overLimit: 'Hold',
      note: null,
    });
  });

  it('asks once, in words, and sends nothing when it is closed', async () => {
    const user = userEvent.setup();
    const transport = show();
    await user.click(await approveButton());
    await user.click(
      await screen.findByRole('button', {
        name: en['common.action.close'],
      })
    );
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(calls(transport, 'ProviderSlots.approvePayoutBatch')).toHaveLength(
      0
    );
  });

  it('needs a note to send the held ones too and shows PW_Error_Prv_Needs_Note next to it', async () => {
    const user = userEvent.setup();
    const transport = show();
    await user.click(
      await screen.findByLabelText(en['stipendsScreen.batch.sendHeld'])
    );
    await user.click(await approveButton());
    const note = screen.getByLabelText(
      new RegExp(en['stipendsScreen.batch.note'].replace('?', '\\?'))
    );
    expect(note).toHaveAccessibleDescription(
      expect.stringContaining(en['providerSlots.error.needsNote'])
    );
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(calls(transport, 'ProviderSlots.approvePayoutBatch')).toHaveLength(
      0
    );
    await user.type(note, 'The board said yes');
    await user.click(await approveButton());
    await user.click(
      await screen.findByRole('button', {
        name: en['stipendsScreen.batch.confirmYes'],
      })
    );
    await screen.findByText(en['stipendsScreen.batch.approved']);
    expect(
      calls(transport, 'ProviderSlots.approvePayoutBatch')[0]?.input
    ).toEqual({
      batchId: BATCH_ID,
      overLimit: 'Send',
      note: 'The board said yes',
    });
  });

  it.each([
    ['PW_Error_Prv_Bad_Status_Change', 'providerSlots.error.badStatusChange'],
    ['PW_Error_Not_Authorized', 'shared.error.notAuthorized'],
  ] as const)('shows %s in plain words', async (labelKey, messageKey) => {
    const user = userEvent.setup();
    show({ failures: { 'ProviderSlots.approvePayoutBatch': labelKey } });
    await user.click(await approveButton());
    await user.click(
      await screen.findByRole('button', {
        name: en['stipendsScreen.batch.confirmYes'],
      })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(en[messageKey]);
  });

  it('shows a Draft batch of 250 payouts 200 at a time and lists every held one', async () => {
    const user = userEvent.setup();
    const lines = Array.from({ length: 250 }, (_, i) =>
      line(i + 1, i % 50 === 0)
    );
    const transport = show({ handlers: batchOf(lines) });
    const table = await screen.findByRole('table', { name: 'Payouts (250)' });
    expect(within(table).getAllByRole('row')).toHaveLength(201);
    const held = screen.getByRole('table', {
      name: /Over the yearly limit \(5\)/,
    });
    expect(within(held).getAllByRole('row')).toHaveLength(6);
    await user.click(
      screen.getByRole('button', { name: en['stipendsScreen.batch.more'] })
    );
    await waitFor(() =>
      expect(within(table).getAllByRole('row')).toHaveLength(251)
    );
    expect(
      calls(transport, 'ProviderSlots.getPayoutBatch').map(call => call.input)
    ).toContainEqual({
      batchId: BATCH_ID,
      afterPayoutId: lines[199]?.payoutId,
    });
    expect(
      screen.queryByRole('button', { name: en['stipendsScreen.batch.more'] })
    ).toBeNull();
  });

  it('approves with the keyboard alone and passes axe', async () => {
    const user = userEvent.setup();
    const transport = show();
    const approve = await approveButton();
    await expectNoAxeViolations();
    while (document.activeElement !== approve) {
      await user.tab();
    }
    expect(approve).toHaveFocus();
    await user.keyboard('{Enter}');
    const yes = await screen.findByRole('button', {
      name: en['stipendsScreen.batch.confirmYes'],
    });
    while (document.activeElement !== yes) {
      await user.tab();
    }
    await user.keyboard('{Enter}');
    await screen.findByText(en['stipendsScreen.batch.approved']);
    expect(calls(transport, 'ProviderSlots.approvePayoutBatch')).toHaveLength(
      1
    );
    await expectNoAxeViolations();
  });
});
