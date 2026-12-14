import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type ExpenseClaimView,
  type RecordResult,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { renderRoutes, renderWithProviders } from '@/test/render';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { PayoutBatchScreen } from './PayoutBatchScreen';
import { PayoutWizardScreen } from './PayoutWizardScreen';
import {
  batchRoute,
  lastMonth,
  PAGE_SIZE,
  payoutPublishError,
  sortClaims,
  summarize,
} from './stipends';
import { StipendsScreen } from './StipendsScreen';

function claim(overrides: Partial<ExpenseClaimView> = {}): ExpenseClaimView {
  return sample('ExpenseClaimView', {
    claimId: 'a0C000000000001AAA',
    contactName: 'Ana Ruiz',
    kind: 'Mileage',
    claimDate: '2027-02-10',
    amount: 12.5,
    status: 'Submitted',
    ...overrides,
  }) as ExpenseClaimView;
}

const THREE: ExpenseClaimView[] = [
  claim({
    claimId: 'c3',
    contactName: 'Cy Lee',
    claimDate: '2027-02-12',
    amount: 40,
  }),
  claim({
    claimId: 'c1',
    contactName: 'Ana Ruiz',
    claimDate: '2027-02-10',
    amount: 12.5,
  }),
  claim({
    claimId: 'c2',
    contactName: 'Bo Chen',
    kind: 'Meals',
    claimDate: '2027-02-11',
    amount: 8,
  }),
];

const ok = (id: string): RecordResult =>
  sample('RecordResult', {
    recordId: id,
    success: true,
    errorKey: null,
  }) as RecordResult;

function client(options: MockTransportOptions = {}, rows = THREE) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ProviderSlots.listExpenseClaims': () => rows,
      'ProviderSlots.decideExpenseClaims': ({ claimIds }) =>
        (claimIds as string[]).map(ok),
      'ProviderSlots.buildPayoutBatch': ({ range }) => ({
        batchId: 'a0B000000000001AAA',
        range,
        payouts: 3,
        total: 60.5,
        overYearLimit: 1,
        status: 'Draft',
      }),
      'ProviderSlots.exportPayoutCsv': () => ({
        contentVersionId: '068000000000001AAA',
        fileName: 'payouts-2027-02.csv',
        downloadUrl:
          '/sfc/servlet.shepherd/version/download/068000000000001AAA',
      }),
      ...options.handlers,
    },
  });
  return { transport, client: createConsoleClient(transport) };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

function showList(options: MockTransportOptions = {}, rows = THREE) {
  const made = client(options, rows);
  renderWithProviders(<StipendsScreen client={made.client} />, {
    route: '/stipends',
  });
  return made;
}

function showWizard(options: MockTransportOptions = {}) {
  const made = client(options);
  renderWithProviders(<PayoutWizardScreen client={made.client} />, {
    route: '/stipends/payout',
  });
  return made;
}

function showBatch(options: MockTransportOptions = {}, over = 0) {
  const made = client(options);
  renderRoutes(
    [
      {
        path: '/stipends/batch/:batchId',
        element: <PayoutBatchScreen client={made.client} />,
      },
    ],
    { route: batchRoute('a0B000000000001AAA', over) }
  );
  return made;
}

describe('Stipends and expenses (PRV-007)', () => {
  it('lists Submitted claims by date with the person, kind, and amount', async () => {
    const { transport } = showList();
    const table = await screen.findByRole('table', {
      name: 'Claims to check (3)',
    });
    expect(
      within(table)
        .getAllByRole('rowheader')
        .map(cell => cell.textContent)
    ).toEqual(['Ana Ruiz', 'Bo Chen', 'Cy Lee']);
    expect(within(table).getByText('Meals')).toBeInTheDocument();
    expect(within(table).getByText('40.00')).toBeInTheDocument();
    expect(
      calls(transport, 'ProviderSlots.listExpenseClaims')[0]?.input
    ).toEqual({
      statuses: ['Submitted'],
    });
  });

  it('sorts by amount, largest first', async () => {
    const user = userEvent.setup();
    showList();
    await user.selectOptions(
      await screen.findByLabelText(en['stipendsScreen.list.sort']),
      'amount'
    );
    expect(
      screen.getAllByRole('rowheader').map(cell => cell.textContent)
    ).toEqual(['Cy Lee', 'Ana Ruiz', 'Bo Chen']);
  });

  it('approves the picked claims with the note and takes them off the list', async () => {
    const user = userEvent.setup();
    const { transport } = showList();
    await user.click(
      await screen.findByRole('checkbox', {
        name: /Pick the claim from Ana Ruiz/,
      })
    );
    await user.click(
      screen.getByRole('checkbox', { name: /Pick the claim from Cy Lee/ })
    );
    await user.type(
      screen.getByLabelText(new RegExp(`^${en['stipendsScreen.list.note']}`)),
      'Board said yes'
    );
    await user.click(screen.getByRole('button', { name: /^Approve/ }));
    expect(await screen.findByText('2 claims approved.')).toBeInTheDocument();
    expect(
      calls(transport, 'ProviderSlots.decideExpenseClaims')[0]?.input
    ).toEqual({
      claimIds: ['c1', 'c3'],
      outcome: 'Approved',
      note: 'Board said yes',
    });
    expect(
      screen.getAllByRole('rowheader').map(cell => cell.textContent)
    ).toEqual(['Bo Chen']);
  });

  it('rejects a claim without a note', async () => {
    const user = userEvent.setup();
    const { transport } = showList();
    await user.click(
      await screen.findByRole('checkbox', {
        name: /Pick the claim from Bo Chen/,
      })
    );
    await user.click(screen.getByRole('button', { name: /^Reject/ }));
    expect(await screen.findByText('1 claim rejected.')).toBeInTheDocument();
    expect(
      calls(transport, 'ProviderSlots.decideExpenseClaims')[0]?.input
    ).toEqual({
      claimIds: ['c2'],
      outcome: 'Declined',
      note: null,
    });
  });

  it('shows PW_Error_Prv_Needs_Note on a row in plain words and keeps it', async () => {
    const user = userEvent.setup();
    showList({
      handlers: {
        'ProviderSlots.decideExpenseClaims': ({ claimIds }) =>
          (claimIds as string[]).map(id =>
            id === 'c3'
              ? (sample('RecordResult', {
                  recordId: id,
                  success: false,
                  errorKey: 'PW_Error_Prv_Needs_Note',
                }) as RecordResult)
              : ok(id)
          ),
      },
    });
    await user.click(
      await screen.findByRole('checkbox', { name: 'Pick all on this page' })
    );
    await user.click(screen.getByRole('button', { name: /^Approve/ }));
    expect(
      await screen.findByText(
        `1 claim was not changed: ${en['providerSlots.error.needsNote']}`
      )
    ).toBeInTheDocument();
    expect(
      screen.getAllByRole('rowheader').map(cell => cell.textContent)
    ).toEqual(['Cy Lee']);
    expect(screen.getByText('1 picked')).toBeInTheDocument();
  });

  it('shows PW_Error_Too_Many in plain words', async () => {
    const user = userEvent.setup();
    showList({
      failures: { 'ProviderSlots.decideExpenseClaims': 'PW_Error_Too_Many' },
    });
    await user.click(
      await screen.findByRole('checkbox', {
        name: /Pick the claim from Bo Chen/,
      })
    );
    await user.click(screen.getByRole('button', { name: /^Approve/ }));
    expect(
      await screen.findByText(en['shared.error.tooMany'])
    ).toBeInTheDocument();
  });

  it('pages 200 claims and picks all 200 in one call', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      claim({
        claimId: `c${String(i).padStart(3, '0')}`,
        contactName: `Person ${String(i).padStart(3, '0')}`,
      })
    );
    const { transport } = showList({}, many);
    const table = await screen.findByRole('table');
    expect(within(table).getAllByRole('rowheader')).toHaveLength(PAGE_SIZE);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: /Next page/ }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    await user.click(
      screen.getByRole('checkbox', { name: 'Pick all on this page' })
    );
    expect(screen.getByText('25 picked')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Pick all 200' }));
    expect(screen.getByText('200 picked')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^Approve/ }));
    expect(await screen.findByText('200 claims approved.')).toBeInTheDocument();
    expect(
      calls(transport, 'ProviderSlots.decideExpenseClaims')[0]?.input
    ).toMatchObject({ claimIds: many.map(row => row.claimId) });
    expect(
      screen.getByText(en['stipendsScreen.list.empty'])
    ).toBeInTheDocument();
  });

  it('sorts ties by date and Id so the order holds', () => {
    expect(
      sortClaims(
        [
          claim({ claimId: 'b', amount: 5 }),
          claim({ claimId: 'a', amount: 5 }),
        ],
        'amount'
      ).map(row => row.claimId)
    ).toEqual(['a', 'b']);
  });

  it('counts saved and refused rows', () => {
    const summary = summarize([
      ok('x'),
      sample('RecordResult', {
        recordId: 'y',
        success: false,
        errorKey: 'PW_Error_Unknown_Key',
      }) as RecordResult,
    ]);
    expect([...summary.saved]).toEqual(['x']);
    expect(summary.failedCount).toBe(1);
    expect(summary.firstFailure).toBe('common.error.generic');
  });

  it('passes axe on the list', async () => {
    showList();
    await screen.findByRole('table');
    await expectNoAxeViolations();
  });
});

describe('Build a payout wizard (PRV-007)', () => {
  it('starts on last month', () => {
    expect(lastMonth(new Date(2027, 2, 14))).toEqual({
      startDate: '2027-02-01',
      endDate: '2027-02-28',
    });
    expect(lastMonth(new Date(2027, 0, 5))).toEqual({
      startDate: '2026-12-01',
      endDate: '2026-12-31',
    });
  });

  it('passes the blue-button test and builds the batch through buildPayoutBatch', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = showWizard().transport;
      },
    });
    expect(visited).toEqual(['range', 'review']);
    expect(
      calls(transport, 'ProviderSlots.buildPayoutBatch')[0]?.input
    ).toEqual({
      range: lastMonth(),
    });
    expect(
      await screen.findByText(
        '3 payouts are ready, for 60.50 in all. Nothing is sent until you approve them.'
      )
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Download the CSV/ })
    ).toHaveAttribute('href', batchRoute('a0B000000000001AAA', 1));
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => showWizard(),
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('catches a last day before the first day', async () => {
    const user = userEvent.setup();
    showWizard();
    const start = await screen.findByLabelText(
      en['stipendsScreen.payout.range.start']
    );
    await user.clear(start);
    await user.type(start, '2027-03-10');
    const end = screen.getByLabelText(en['stipendsScreen.payout.range.end']);
    await user.clear(end);
    await user.type(end, '2027-03-01');
    await user.click(screen.getByRole('button', { name: /Next/ }));
    expect(
      await screen.findByText(en['stipendsScreen.payout.range.endBeforeStart'])
    ).toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Validation', 'shared.error.validation', 'range'],
    [
      'PW_Error_Prv_Slot_Not_Ready',
      'providerSlots.error.slotNotReady',
      'review',
    ],
  ] as const)(
    'shows %s from buildPayoutBatch in plain words on the right step',
    async (labelKey, messageKey, stepId) => {
      const user = userEvent.setup();
      showWizard({ failures: { 'ProviderSlots.buildPayoutBatch': labelKey } });
      await screen.findByLabelText(en['stipendsScreen.payout.range.start']);
      await user.click(screen.getByRole('button', { name: /Next/ }));
      await user.click(await screen.findByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
      await waitFor(() =>
        expect(document.querySelector('[data-pw-wizard-step]')).toHaveAttribute(
          'data-pw-wizard-step',
          stepId
        )
      );
    }
  );

  it('leaves errors that are not service answers to the wizard', () => {
    expect(payoutPublishError(new Error('offline'))).toBeNull();
    expect(
      payoutPublishError(new PwApiError('PW_Error_Validation', 'x'))
    ).toMatchObject({ stepId: 'range', field: 'startDate' });
  });

  it('passes axe on the dates step', async () => {
    showWizard();
    await screen.findByLabelText(en['stipendsScreen.payout.range.start']);
    await expectNoAxeViolations();
  });
});

describe('Payout batch (PRV-007)', () => {
  it('makes the CSV and links to the file in the org', async () => {
    const user = userEvent.setup();
    const { transport } = showBatch();
    await user.click(
      await screen.findByRole('button', { name: /Download CSV/ })
    );
    const link = await screen.findByRole('link', {
      name: 'Your CSV is ready: payouts-2027-02.csv',
    });
    expect(link).toHaveAttribute(
      'href',
      '/sfc/servlet.shepherd/version/download/068000000000001AAA'
    );
    expect(calls(transport, 'ProviderSlots.exportPayoutCsv')[0]?.input).toEqual(
      {
        batchId: 'a0B000000000001AAA',
      }
    );
  });

  it('never links to another site', async () => {
    const user = userEvent.setup();
    showBatch({
      handlers: {
        'ProviderSlots.exportPayoutCsv': () => ({
          contentVersionId: '068000000000001AAA',
          fileName: 'payouts.csv',
          downloadUrl: '//elsewhere.example/payouts.csv',
        }),
      },
    });
    await user.click(
      await screen.findByRole('button', { name: /Download CSV/ })
    );
    await waitFor(() =>
      expect(screen.getByRole('button', { name: /Download CSV/ })).toBeEnabled()
    );
    expect(
      screen.queryByRole('link', { name: /Your CSV is ready/ })
    ).toBeNull();
  });

  it('warns about payouts over the yearly limit', async () => {
    showBatch({}, 2);
    expect(
      await screen.findByText(
        '2 payouts put people over the yearly limit. Check them before you pay.'
      )
    ).toBeInTheDocument();
  });

  it('shows PW_Error_Not_Found in plain words', async () => {
    const user = userEvent.setup();
    showBatch({
      failures: { 'ProviderSlots.exportPayoutCsv': 'PW_Error_Not_Found' },
    });
    await user.click(
      await screen.findByRole('button', { name: /Download CSV/ })
    );
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
  });

  it('passes axe on the batch page', async () => {
    showBatch({}, 1);
    await screen.findByRole('button', { name: /Download CSV/ });
    await expectNoAxeViolations();
  });
});
