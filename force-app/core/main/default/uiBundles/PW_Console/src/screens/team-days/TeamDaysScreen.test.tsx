import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type PartnerReportRow,
  type ProgramView,
  type TeamDayView,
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
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { MakeShiftScreen } from './MakeShiftScreen';
import { monthOf, PartnerReportScreen } from './PartnerReportScreen';
import { sortByDates, TeamDaysScreen } from './TeamDaysScreen';
import {
  createMakeShiftWizard,
  firstOpenDay,
  makeShiftLink,
  rolesFor,
  toConvertTeamDay,
} from './teamDays';

const ACME = 'a0PPW0000000000101';
const FOOD_BANK = 'a0PPW0000000000201';
const SORTER = 'a0PPW0000000000301';
const EVENT = 'a0PPW0000000000401';

function request(overrides: Partial<TeamDayView> = {}): TeamDayView {
  return sample('TeamDayView', {
    requestId: ACME,
    companyName: 'Acme Logistics',
    contactName: 'Rosa Diaz',
    headcount: 12,
    earliestDate: '2027-03-06',
    latestDate: '2027-03-13',
    status: 'New',
    eventId: null,
    closedDays: [],
    ...overrides,
  }) as TeamDayView;
}

function program(overrides: Partial<ProgramView> = {}): ProgramView {
  return sample('ProgramView', {
    programId: FOOD_BANK,
    name: 'Food Bank',
    status: 'Active',
    roles: [
      {
        roleId: SORTER,
        name: 'Sorter',
        visibility: 'Same as Program',
        kind: 'Shift',
      },
    ],
    ...overrides,
  }) as ProgramView;
}

function setupList(rows: TeamDayView[], options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Groups.listTeamDayRequests': () => rows,
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <TeamDaysScreen client={createConsoleClient(transport)} />,
    { route: '/groups/team-days' }
  );
  return { transport, view };
}

function setupWizard(
  options: MockTransportOptions & {
    requests?: TeamDayView[];
    programs?: ProgramView[];
    route?: string;
  } = {}
) {
  const { requests = [request()], programs = [program()], route } = options;
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Groups.listTeamDayRequests': () => requests,
      'ShiftGeneration.listPrograms': () => programs,
      'Groups.convertTeamDay': ({ request: asked }) =>
        request({
          requestId: asked.requestId,
          status: 'Scheduled',
          eventId: EVENT,
        }),
      ...options.handlers,
    },
  });
  renderWithProviders(
    <MakeShiftScreen client={createConsoleClient(transport)} />,
    { route: route ?? makeShiftLink(ACME) }
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

/** Presses the blue button until the review step's Publish shows, then Publish. */
async function publishWithDefaults(user: ReturnType<typeof userEvent.setup>) {
  await screen.findByRole('heading', {
    name: en['teamDays.wizard.program.question'],
  });
  for (let i = 0; i < 10; i += 1) {
    const publish = screen.queryByRole('button', {
      name: new RegExp(en['common.action.publish']),
    });
    if (publish) {
      await user.click(publish);
      return;
    }
    await user.click(
      screen.getByRole('button', {
        name: new RegExp(`^${en['common.action.next']}`),
      })
    );
  }
  throw new Error('The wizard never reached Publish');
}

describe('Team days list (GRP-005)', () => {
  it('shows the requests to plan from listTeamDayRequests', async () => {
    const { transport, view } = setupList([request()]);
    expect(
      await screen.findByRole('rowheader', { name: 'Acme Logistics' })
    ).toBeInTheDocument();
    expect(calls(transport, 'Groups.listTeamDayRequests')[0]?.input).toEqual({
      statuses: ['New', 'In Review'],
    });
    expect(
      screen.getByText('March 6, 2027 to March 13, 2027')
    ).toBeInTheDocument();
    expect(screen.getByText(en['teamDays.status.new'])).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'Make shift for Acme Logistics' })
    ).toHaveAttribute('href', makeShiftLink(ACME));
    await expectNoAxeViolations(view.container);
  });

  it('flags a closed date in words with an icon, not color alone', async () => {
    setupList([
      request({ closedDays: [{ closedOn: '2027-03-06', reason: 'Holiday' }] }),
    ]);
    const flag = await screen.findByText('Closed March 6, 2027: Holiday');
    expect(
      flag.closest('.pw-team-days__closed')?.querySelector('svg')
    ).not.toBeNull();
  });

  it('links a planned request to its event instead of Make shift', async () => {
    setupList([request({ status: 'Scheduled', eventId: EVENT })]);
    const open = await screen.findByRole('link', {
      name: 'Open event for Acme Logistics',
    });
    expect(open.getAttribute('href')).toContain(
      `/lightning/r/PW_Event__c/${EVENT}/view`
    );
    expect(
      screen.queryByRole('link', { name: /Make shift/ })
    ).not.toBeInTheDocument();
  });

  it('asks for every status when the filter shows all requests', async () => {
    const user = userEvent.setup();
    const { transport } = setupList([request()]);
    await screen.findByRole('rowheader', { name: 'Acme Logistics' });
    await user.selectOptions(
      screen.getByLabelText(en['teamDays.list.show']),
      'all'
    );
    await waitFor(() =>
      expect(calls(transport, 'Groups.listTeamDayRequests')).toHaveLength(2)
    );
    expect(calls(transport, 'Groups.listTeamDayRequests')[1]?.input).toEqual({
      statuses: ['New', 'In Review', 'Scheduled', 'Declined', 'Completed'],
    });
  });

  it('pages and sorts 200 requests, by keyboard', async () => {
    const user = userEvent.setup();
    const rows = Array.from({ length: 200 }, (_, n) =>
      request({
        requestId: `a0PPW${String(n).padStart(13, '0')}`,
        companyName: `Company ${String(n).padStart(3, '0')}`,
        earliestDate: `2027-${String((n % 12) + 1).padStart(2, '0')}-10`,
        latestDate: null,
      })
    );
    setupList(rows);
    await screen.findByText('Page 1 of 8');
    expect(screen.getAllByRole('rowheader')).toHaveLength(25);
    expect(screen.getAllByRole('rowheader')[0]).toHaveTextContent(
      'Company 000'
    );
    screen.getByRole('button', { name: /Next/ }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    screen
      .getByRole('button', { name: en['teamDays.list.sort.soonest'] })
      .focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    expect(screen.getAllByRole('rowheader')[0]).toHaveTextContent(
      'Company 011'
    );
  });

  it('says what to do when there is nothing to plan', async () => {
    setupList([]);
    expect(
      await screen.findByText(en['teamDays.list.empty'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: en['teamDays.list.empty.all'] })
    ).toBeInTheDocument();
  });

  it('offers Try again when listTeamDayRequests fails', async () => {
    setupList([], {
      failures: { 'Groups.listTeamDayRequests': 'PW_Error_Validation' },
    });
    expect(
      await screen.findByRole('button', { name: /Try again/ })
    ).toBeInTheDocument();
  });

  it('sorts requests with no dates last', () => {
    const none = request({ requestId: 'x', earliestDate: null });
    const later = request({ requestId: 'y', earliestDate: '2027-05-01' });
    const sooner = request({ requestId: 'z', earliestDate: '2027-04-01' });
    expect(
      sortByDates([none, later, sooner], true).map(r => r.requestId)
    ).toEqual(['z', 'y', 'x']);
    expect(
      sortByDates([none, later, sooner], false).map(r => r.requestId)
    ).toEqual(['y', 'z', 'x']);
  });
});

describe('Make shift wizard (GRP-005)', () => {
  it('passes the blue-button test and publishes through convertTeamDay', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupWizard();
      },
    });
    expect(visited).toEqual([
      'program',
      'role',
      'when',
      'spots',
      'eventName',
      'review',
    ]);
    const asked = calls(transport, 'Groups.convertTeamDay')[0]?.input as {
      request: ReturnType<typeof toConvertTeamDay>;
    };
    expect(asked.request).toMatchObject({
      requestId: ACME,
      programId: FOOD_BANK,
      roleId: SORTER,
      reservedSpots: 12,
      eventName: 'Acme Logistics team day',
      startsAt: new Date('2027-03-06T09:00:00').toISOString(),
      endsAt: new Date('2027-03-06T12:00:00').toISOString(),
    });
    expect(
      screen.getByText("Acme Logistics's team day is on the schedule.")
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: /Open the event/ })
    ).toBeInTheDocument();
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setupWizard(),
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('offers only the roles of the picked program', async () => {
    const user = userEvent.setup();
    setupWizard({
      programs: [
        program(),
        program({
          programId: 'a0PPW0000000000202',
          name: 'Park Cleanup',
          roles: [
            {
              roleId: 'a0PPW0000000000302',
              name: 'Litter Picker',
              visibility: 'Same as Program',
              kind: 'Shift',
            },
            {
              roleId: 'a0PPW0000000000303',
              name: 'Trail Crew',
              visibility: 'Same as Program',
              kind: 'Shift',
            },
          ],
        }),
        program({
          programId: 'a0PPW0000000000203',
          name: 'Old Drive',
          status: 'Draft',
        }),
      ],
    });
    await screen.findByRole('heading', {
      name: en['teamDays.wizard.program.question'],
    });
    expect(screen.queryByText('Old Drive')).not.toBeInTheDocument();
    await user.click(screen.getByText('Park Cleanup'));
    await user.click(
      screen.getByRole('button', {
        name: new RegExp(`^${en['common.action.next']}`),
      })
    );
    const roles = within(
      screen.getByRole('combobox', { name: en['teamDays.wizard.role.field'] })
    )
      .getAllByRole('option')
      .map(o => o.textContent)
      .filter(Boolean);
    expect(roles).toEqual(
      expect.arrayContaining(['Litter Picker', 'Trail Crew'])
    );
    expect(roles).not.toContain('Sorter');
  });

  it('starts on the first open day and refuses a closed day', () => {
    const closed = request({
      closedDays: [{ closedOn: '2027-03-06', reason: 'Holiday' }],
    });
    expect(firstOpenDay(closed)).toBe('2027-03-07');
    const wizard = createMakeShiftWizard({
      client: createConsoleClient(createMockTransport()),
      request: closed,
      programs: [program()],
      defaultEventName: 'Acme Logistics team day',
    });
    const when = wizard.steps.find(step => step.id === 'when');
    const i18n = { formatDate: (d: string) => d } as never;
    expect(
      when?.validate?.(
        { date: '2027-03-06', start: '09:00', end: '12:00' },
        i18n
      )
    ).toEqual([
      {
        field: 'date',
        key: 'teamDays.wizard.when.closed',
        params: { date: '2027-03-06', reason: 'Holiday' },
      },
    ]);
    expect(rolesFor([program()], 'nope')).toEqual([]);
  });

  it('shows the Not found message in plain words when the request is gone at Publish', async () => {
    const user = userEvent.setup();
    setupWizard({
      failures: { 'Groups.convertTeamDay': 'PW_Error_Not_Found' },
    });
    await publishWithDefaults(user);
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', {
        name: new RegExp(en['common.action.publish']),
      })
    ).toBeInTheDocument();
  });

  it('shows the Validation message in plain words on the role step', async () => {
    const user = userEvent.setup();
    setupWizard({
      failures: { 'Groups.convertTeamDay': 'PW_Error_Validation' },
    });
    await publishWithDefaults(user);
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('heading', {
        name: en['teamDays.wizard.role.question'],
      })
    ).toBeInTheDocument();
  });

  it('explains a request that is gone before the steps open', async () => {
    setupWizard({ requests: [] });
    expect(
      await screen.findByText(en['teamDays.wizard.gone'])
    ).toBeInTheDocument();
  });

  it('sends a planned request to its event', async () => {
    setupWizard({
      requests: [request({ status: 'Scheduled', eventId: EVENT })],
    });
    expect(
      await screen.findByText(en['teamDays.wizard.planned'])
    ).toBeInTheDocument();
  });
});

describe('Partner report (GRP-005)', () => {
  const acme = (overrides: Partial<PartnerReportRow> = {}) =>
    sample('PartnerReportRow', {
      accountId: 'a0PPW0000000000501',
      companyName: 'Acme Logistics',
      volunteers: 3,
      hours: 20,
      matchingRate: 10,
      matchingAmount: 200,
      ...overrides,
    }) as PartnerReportRow;

  it('shows hours by company for this month from getPartnerReport', async () => {
    const transport = createMockTransport({
      handlers: { 'Groups.getPartnerReport': () => [acme()] },
    });
    const view = renderWithProviders(
      <PartnerReportScreen client={createConsoleClient(transport)} />,
      { route: '/groups/partner-report' }
    );
    const row = (
      await screen.findByRole('rowheader', { name: 'Acme Logistics' })
    ).closest('tr') as HTMLElement;
    expect(within(row).getByText('3')).toBeInTheDocument();
    expect(within(row).getByText('20')).toBeInTheDocument();
    expect(within(row).getByText('200.00')).toBeInTheDocument();
    expect(calls(transport, 'Groups.getPartnerReport')[0]?.input).toEqual({
      range: monthOf(),
    });
    await expectNoAxeViolations(view.container);
  });

  it('says when the dates are in the wrong order and does not ask', async () => {
    const user = userEvent.setup();
    const transport = createMockTransport();
    renderWithProviders(
      <PartnerReportScreen client={createConsoleClient(transport)} />,
      { route: '/groups/partner-report' }
    );
    await screen.findByRole('table');
    const to = screen.getByLabelText(en['teamDays.report.to']);
    await user.clear(to);
    await user.type(to, '2000-01-01');
    expect(
      await screen.findByText(en['teamDays.report.badRange'])
    ).toBeInTheDocument();
    expect(calls(transport, 'Groups.getPartnerReport')).toHaveLength(1);
  });

  it('works out the first and last day of a month', () => {
    expect(monthOf(new Date(2027, 1, 14))).toEqual({
      startDate: '2027-02-01',
      endDate: '2027-02-28',
    });
  });
});
