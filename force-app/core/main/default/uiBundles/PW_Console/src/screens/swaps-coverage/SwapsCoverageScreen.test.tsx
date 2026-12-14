import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type { CoverageView, RecordResult, SwapOffer } from '@/api/generated';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import { en, keyByCustomLabel } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import {
  assignmentFixtures,
  contactFixtures,
  coverageRequestFixtures,
  shiftFixtures,
  shiftSwapFixtures,
} from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import { SwapsCoverageScreen } from './SwapsCoverageScreen';
import { route } from './route';
import { localTime, sortSwaps, summarize } from './swapsQueue';

const shiftOf = (index: number) => shiftFixtures[index % shiftFixtures.length]!;
const nameOf = (index: number) =>
  contactFixtures[index % contactFixtures.length]!.Name;

/** Claimed swaps built from the shared Shift Swap, Shift, and Contact fixtures. */
function claimedSwaps(count: number): SwapOffer[] {
  return Array.from({ length: count }, (_, index) => {
    const swap = shiftSwapFixtures[index % shiftSwapFixtures.length]!;
    const shift = shiftOf(index);
    const start = new Date(shift.PW_Start__c);
    start.setUTCDate(start.getUTCDate() + index);
    return {
      swapId: `${swap.Id.slice(0, 12)}${String(index).padStart(6, '0')}`,
      assignmentId: swap.PW_Offered_Booking__c,
      shiftId: shift.Id,
      shiftName: `${shift.Name} #${index}`,
      startsAt: start.toISOString(),
      offeredByName: nameOf(index),
      claimedByName: nameOf(index + 1),
      status: 'Claimed',
      note: index === 0 ? 'Family trip' : null,
    };
  });
}

function coverage(
  status: CoverageView['status'],
  overrides: Partial<CoverageView> = {}
): CoverageView {
  const request = coverageRequestFixtures[0]!;
  const shift = shiftFixtures.find(s => s.Id === request.PW_Shift__c)!;
  return {
    coverageId: request.Id,
    shiftId: shift.Id,
    shiftName: shift.Name,
    startsAt: shift.PW_Start__c,
    spotsNeeded: request.PW_Spots_Needed__c ?? 1,
    spotsFilled: 0,
    wavesSent: request.PW_Waves_Sent__c ?? 1,
    status,
    ...overrides,
  };
}

const allSucceed = (ids: string[]): RecordResult[] =>
  ids.map(recordId => ({ recordId, success: true, errorKey: null }));

function setup(
  swaps: SwapOffer[],
  options: MockTransportOptions = {},
  startAt = '/swaps'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Swaps.listSwapsForApproval': () => structuredClone(swaps),
      'Swaps.decideSwaps': ({ decision }) => allSucceed(decision.swapIds),
      'Swaps.listCoverage': ({ filter }) =>
        [
          coverage('Open'),
          coverage('Filled', {
            coverageId: 'a2LPW0000000002AAA',
            spotsFilled: 1,
          }),
        ].filter(row => filter.statuses.includes(row.status)),
      'Swaps.requestCoverage': ({ request }) =>
        coverage('Open', {
          coverageId: 'a2LPW0000000009AAA',
          shiftId: request.shiftId,
          shiftName:
            swaps.find(s => s.shiftId === request.shiftId)?.shiftName ??
            'Shift',
          spotsNeeded: request.spotsNeeded,
        }),
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  const view = renderWithProviders(
    <ApiProvider transport={transport}>
      <SwapsCoverageScreen />
    </ApiProvider>,
    { route: startAt }
  );
  return { transport, user, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const rows = () => screen.getAllByRole('row').slice(1);

describe('Swaps and cover (SWP-003)', () => {
  it('plugs into the Console at #/swaps in the Shifts menu', () => {
    expect(route.path).toBe('swaps');
    expect(route.menu).toMatchObject({
      section: 'shifts',
      labelKey: 'swaps.coverage.title',
    });
  });

  it('renders the waiting swaps from the fixtures on the mock transport', async () => {
    const swaps = claimedSwaps(3);
    const { transport } = setup(swaps);
    expect(
      screen.getByRole('heading', {
        level: 1,
        name: en['swaps.coverage.title'],
      })
    ).toBeInTheDocument();
    expect(
      await screen.findByText('3 swaps are waiting. 0 picked')
    ).toBeInTheDocument();
    expect(rows()).toHaveLength(3);
    expect(screen.getByText(swaps[0]!.shiftName)).toBeInTheDocument();
    expect(screen.getByText('Family trip')).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.listSwapsForApproval')).toHaveLength(1);
  });

  it('approves the picked swap through Swaps.decideSwaps and drops it from the list', async () => {
    const swaps = claimedSwaps(2);
    const { transport, user } = setup(swaps);
    await screen.findByText('2 swaps are waiting. 0 picked');
    await user.click(
      screen.getByRole('checkbox', {
        name: `Pick the swap of ${swaps[0]!.shiftName} from ${swaps[0]!.offeredByName}`,
      })
    );
    await user.type(
      screen.getByLabelText(en['swaps.coverage.note'], { exact: false }),
      'Thanks'
    );
    await user.click(
      screen.getByRole('button', { name: en['swaps.coverage.approve'] })
    );
    expect(await screen.findByText('1 swap was approved.')).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.decideSwaps')[0]?.input).toEqual({
      decision: {
        swapIds: [swaps[0]!.swapId],
        outcome: 'Approved',
        note: 'Thanks',
      },
    });
    expect(rows()).toHaveLength(1);
    expect(screen.queryByText(swaps[0]!.shiftName)).toBeNull();
  });

  it('declines the picked swaps with no note', async () => {
    const swaps = claimedSwaps(2);
    const { transport, user } = setup(swaps);
    await screen.findByText('2 swaps are waiting. 0 picked');
    await user.click(
      screen.getByRole('checkbox', { name: en['swaps.coverage.pickPage'] })
    );
    await user.click(
      screen.getByRole('button', { name: en['swaps.coverage.decline'] })
    );
    expect(
      await screen.findByText('2 swaps were declined.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.decideSwaps')[0]?.input).toMatchObject({
      decision: { outcome: 'Declined', note: null },
    });
    expect(screen.getByText(en['swaps.coverage.empty'])).toBeInTheDocument();
  });

  it('asks to pick a swap first and sends nothing', async () => {
    const { transport, user } = setup(claimedSwaps(1));
    await screen.findByText('1 swap is waiting. 0 picked');
    await user.click(
      screen.getByRole('button', { name: en['swaps.coverage.approve'] })
    );
    expect(screen.getByRole('alert')).toHaveTextContent(
      en['swaps.coverage.pickFirst']
    );
    expect(callsTo(transport, 'Swaps.decideSwaps')).toHaveLength(0);
  });

  it('keeps a swap that was not approved, with the PW_Error_Asg_Not_Eligible message in its row', async () => {
    const swaps = claimedSwaps(2);
    const { user } = setup(swaps, {
      handlers: {
        'Swaps.decideSwaps': ({ decision }) =>
          decision.swapIds.map((recordId, index) => ({
            recordId,
            success: index !== 0,
            errorKey: index === 0 ? 'PW_Error_Asg_Not_Eligible' : null,
          })),
      },
    });
    await screen.findByText('2 swaps are waiting. 0 picked');
    await user.click(
      screen.getByRole('checkbox', { name: en['swaps.coverage.pickPage'] })
    );
    await user.click(
      screen.getByRole('button', { name: en['swaps.coverage.approve'] })
    );
    const notEligible = en[keyByCustomLabel['PW_Error_Asg_Not_Eligible']!];
    const row = (await screen.findByText(swaps[0]!.shiftName)).closest('tr')!;
    expect(within(row).getByRole('alert')).toHaveTextContent(
      `Not changed: ${notEligible}`
    );
    expect(
      screen.getByText(`1 swap was not changed: ${notEligible}`)
    ).toBeInTheDocument();
    expect(rows()).toHaveLength(1);
  });

  it.each([
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
  ] as const)(
    'shows %s in plain words when the decision fails with it',
    async (labelKey, messageKey) => {
      const { user } = setup(claimedSwaps(1), {
        failures: { 'Swaps.decideSwaps': labelKey },
      });
      await screen.findByText('1 swap is waiting. 0 picked');
      await user.click(
        screen.getByRole('checkbox', { name: en['swaps.coverage.pickPage'] })
      );
      await user.click(
        screen.getByRole('button', { name: en['swaps.coverage.approve'] })
      );
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
      expect(screen.queryByText(new RegExp(labelKey))).toBeNull();
      expect(rows()).toHaveLength(1);
    }
  );

  it('keeps 200 swaps usable: sorted by shift start, paged, and reachable by keyboard', async () => {
    const swaps = claimedSwaps(200).reverse();
    const { user } = setup(swaps);
    await screen.findByText('200 swaps are waiting. 0 picked');
    expect(rows()).toHaveLength(25);
    const soonest = sortSwaps(swaps, 'soonest');
    expect(
      within(rows()[0]!).getByText(soonest[0]!.shiftName)
    ).toBeInTheDocument();
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['swaps.coverage.pageNext'],
    });
    next.focus();
    for (let page = 2; page <= 8; page += 1) {
      await user.keyboard('{Enter}');
    }
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(
      within(rows()[24]!).getByText(soonest[199]!.shiftName)
    ).toBeInTheDocument();
    await user.selectOptions(
      screen.getByRole('combobox', { name: /Sort by/ }),
      'latest'
    );
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    expect(
      within(rows()[0]!).getByText(soonest[199]!.shiftName)
    ).toBeInTheDocument();
  });

  it('asks for cover on a swap shift through Swaps.requestCoverage and opens the cover list', async () => {
    const swaps = claimedSwaps(1);
    const { transport, user } = setup(swaps);
    await screen.findByText('1 swap is waiting. 0 picked');
    await user.click(
      screen.getByRole('button', {
        name: `Find cover for ${swaps[0]!.shiftName}`,
      })
    );
    const dialog = await screen.findByRole('dialog');
    const spots = within(dialog).getByRole('textbox', {
      name: /How many people/,
    });
    await user.clear(spots);
    await user.type(spots, '2');
    await user.click(
      within(dialog).getByRole('button', { name: en['swaps.coverage.send'] })
    );
    expect(
      await screen.findByText(
        `We asked for cover on ${swaps[0]!.shiftName}. The first wave went out.`
      )
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.requestCoverage')[0]?.input).toEqual({
      request: { shiftId: swaps[0]!.shiftId, spotsNeeded: 2, reason: null },
    });
    expect(
      screen.getByRole('tab', { name: en['swaps.coverage.tab.coverage'] })
    ).toHaveAttribute('aria-selected', 'true');
    expect(
      await screen.findByText(coverage('Open').shiftName)
    ).toBeInTheDocument();
  });

  it('refuses fewer than one person with the PW_Error_Validation message and sends nothing', async () => {
    const swaps = claimedSwaps(1);
    const { transport, user } = setup(swaps);
    await screen.findByText('1 swap is waiting. 0 picked');
    await user.click(
      screen.getByRole('button', {
        name: `Find cover for ${swaps[0]!.shiftName}`,
      })
    );
    const dialog = await screen.findByRole('dialog');
    const spots = within(dialog).getByRole('textbox', {
      name: /How many people/,
    });
    await user.clear(spots);
    await user.type(spots, '0');
    await user.click(
      within(dialog).getByRole('button', { name: en['swaps.coverage.send'] })
    );
    expect(
      within(dialog).getByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.requestCoverage')).toHaveLength(0);
  });

  it('shows a refused cover request in plain words inside the box', async () => {
    const swaps = claimedSwaps(1);
    const { user } = setup(swaps, {
      failures: { 'Swaps.requestCoverage': 'PW_Error_Not_Found' },
    });
    await screen.findByText('1 swap is waiting. 0 picked');
    await user.click(
      screen.getByRole('button', {
        name: `Find cover for ${swaps[0]!.shiftName}`,
      })
    );
    const dialog = await screen.findByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', { name: en['swaps.coverage.send'] })
    );
    expect(
      await within(dialog).findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
  });

  it('opens Find cover for the shift named in the link', async () => {
    const shift = shiftOf(0);
    const { transport, user } = setup([], {}, `/swaps?shift=${shift.Id}`);
    const dialog = await screen.findByRole('dialog', {
      name: en['swaps.coverage.findCover'],
    });
    await user.click(
      within(dialog).getByRole('button', { name: en['swaps.coverage.send'] })
    );
    await waitFor(() =>
      expect(
        callsTo(transport, 'Swaps.requestCoverage')[0]?.input
      ).toMatchObject({
        request: { shiftId: shift.Id, spotsNeeded: 1 },
      })
    );
  });

  it('lists Open cover requests through Swaps.listCoverage, and Filled ones when asked', async () => {
    const { transport, user } = setup(claimedSwaps(1));
    await screen.findByText('1 swap is waiting. 0 picked');
    const coverTab = screen.getByRole('tab', {
      name: en['swaps.coverage.tab.swaps'],
    });
    coverTab.focus();
    await user.keyboard('{ArrowRight}');
    expect(
      screen.getByRole('tab', { name: en['swaps.coverage.tab.coverage'] })
    ).toHaveFocus();
    expect(await screen.findByText('0 of 1')).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.listCoverage')[0]?.input).toEqual({
      filter: { statuses: ['Open'], range: null },
    });
    await user.click(
      screen.getByRole('checkbox', { name: en['swaps.coverage.status.filled'] })
    );
    expect(await screen.findByText('1 of 1')).toBeInTheDocument();
    expect(callsTo(transport, 'Swaps.listCoverage')[1]?.input).toEqual({
      filter: { statuses: ['Open', 'Filled'], range: null },
    });
    await user.click(
      screen.getByRole('checkbox', { name: en['swaps.coverage.status.open'] })
    );
    await waitFor(() => expect(screen.queryByText('0 of 1')).toBeNull());
    expect(screen.getByText('1 of 1')).toBeInTheDocument();
  });

  it('shows a failed load in plain words with a way to try again', async () => {
    const { transport, user } = setup(claimedSwaps(1), {
      failures: { 'Swaps.listSwapsForApproval': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByText(en['shared.error.unexpected'])
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /try again/i }));
    expect(callsTo(transport, 'Swaps.listSwapsForApproval')).toHaveLength(2);
  });

  it('has no axe violations on either tab', async () => {
    const { user, view } = setup(claimedSwaps(3));
    await screen.findByText('3 swaps are waiting. 0 picked');
    await expectNoAxeViolations(view.container);
    await user.click(
      screen.getByRole('tab', { name: en['swaps.coverage.tab.coverage'] })
    );
    await screen.findByText('0 of 1');
    await expectNoAxeViolations(view.container);
  });

  it('works out each decision and the local time', () => {
    expect(
      summarize([
        { recordId: 'a', success: true, errorKey: null },
        { recordId: 'b', success: false, errorKey: 'PW_Error_Not_Found' },
        { recordId: null, success: false, errorKey: 'PW_Error_Not_Found' },
      ])
    ).toEqual({
      succeeded: ['a'],
      failed: new Map([['b', 'PW_Error_Not_Found']]),
    });
    expect(localTime(new Date(2027, 0, 3, 9, 5).toISOString())).toBe('09:05');
    expect(assignmentFixtures.length).toBeGreaterThan(0);
  });

  it('shows a failed cover list in plain words and loads it again on request', async () => {
    const { transport, user } = setup(claimedSwaps(1), {
      failures: { 'Swaps.listCoverage': 'PW_Error_Validation' },
    });
    await screen.findByText('1 swap is waiting. 0 picked');
    await user.click(
      screen.getByRole('tab', { name: en['swaps.coverage.tab.coverage'] })
    );
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /try again/i }));
    await waitFor(() =>
      expect(callsTo(transport, 'Swaps.listCoverage')).toHaveLength(2)
    );
  });

  it('closes Find cover from a link without sending, and sorts by who gave the shift away', async () => {
    const swaps = claimedSwaps(3);
    const { transport, user } = setup(
      swaps,
      {},
      `/swaps?shift=${swaps[0]!.shiftId}`
    );
    await screen.findByRole('dialog');
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(callsTo(transport, 'Swaps.requestCoverage')).toHaveLength(0);
    await user.selectOptions(
      screen.getByRole('combobox', { name: /Sort by/ }),
      'offeredBy'
    );
    const byName = sortSwaps(swaps, 'offeredBy');
    expect(
      within(rows()[0]!).getByText(byName[0]!.shiftName)
    ).toBeInTheDocument();
  });
});
