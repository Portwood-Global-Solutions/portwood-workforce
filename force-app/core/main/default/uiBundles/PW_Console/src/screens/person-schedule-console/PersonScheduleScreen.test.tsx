import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import {
  createConsoleClient,
  PwApiError,
  type AssignmentView,
  type HoursTotals,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { renderRoutes, renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { contactFixtures } from '@/test/fixtures';
import { PersonScheduleScreen } from './PersonScheduleScreen';
import { clock, rangeFor, sortSchedule } from './schedule';
import { route } from './route';

const i18n = createTranslator('en', { strict: true });
const { t } = i18n;

// Wednesday, January 6, 2027.
const today = () => new Date(2027, 0, 6);
const person = contactFixtures[0]!;
const NAME = `${person.FirstName ?? ''} ${person.LastName}`.trim();

function row(
  index: number,
  day: number,
  overrides: Partial<AssignmentView> = {}
) {
  return sample('AssignmentView', {
    assignmentId: `a0QPW${String(index).padStart(10, '0')}AA`,
    contactId: person.Id,
    contactName: NAME,
    roleName: 'Sorter',
    shiftName: `Shift ${String(index).padStart(3, '0')}`,
    status: 'Confirmed',
    hours: null,
    startsAt: new Date(2027, 0, day, 9).toISOString(),
    endsAt: new Date(2027, 0, day, 12).toISOString(),
    locationName: 'Main Warehouse',
    ...overrides,
  }) as AssignmentView;
}

const SOON = row(1, 9);
const LATER = row(2, 20);
const CAME = row(3, -10, { status: 'Completed', hours: 3 });
const MISSED = row(4, -3, { status: 'No Show' });

function totals(): HoursTotals {
  return sample('HoursTotals', {
    contactId: person.Id,
    hoursThisYear: 12,
    lifetimeHours: 140,
    shiftsCompleted: 31,
    noShows: 2,
  }) as HoursTotals;
}

function setup(options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Assignment.listPersonSchedule': ({ range }) =>
        range.startDate >= '2027-01-06' ? [LATER, SOON] : [CAME, MISSED],
      'Hours.getHoursTotals': () => [totals()],
      ...options.handlers,
    },
  });
  renderWithProviders(
    <PersonScheduleScreen
      client={createConsoleClient(transport)}
      contactId={person.Id}
      today={today}
    />
  );
  return { transport, user: userEvent.setup() };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

describe('PersonScheduleScreen', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <PersonScheduleScreen
        client={createConsoleClient(transport)}
        contactId={person.Id}
        today={today}
      />
    );
    const fixture = sample('AssignmentView') as AssignmentView;
    expect(
      await screen.findByRole('heading', {
        name: t('personSchedule.titleFor', { person: fixture.contactName }),
      })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('calls Assignment.listPersonSchedule through the generated client and shows its answer', async () => {
    const { transport, user } = setup();
    const rows = await screen.findAllByRole('rowheader');
    expect(rows.map(cell => cell.textContent)).toEqual([
      t('personSchedule.row.shift', { role: 'Sorter', shift: 'Shift 001' }),
      t('personSchedule.row.shift', { role: 'Sorter', shift: 'Shift 002' }),
    ]);
    expect(
      callsTo(transport, 'Assignment.listPersonSchedule')[0]?.input
    ).toEqual({
      contactId: person.Id,
      range: { startDate: '2027-01-06', endDate: '2028-01-06' },
    });
    expect(
      screen.getByRole('heading', {
        name: t('personSchedule.titleFor', { person: NAME }),
      })
    ).toBeInTheDocument();

    await user.click(
      screen.getByRole('button', { name: t('personSchedule.view.past') })
    );
    expect(
      await screen.findByText(t('personSchedule.status.noShow'))
    ).toBeInTheDocument();
    expect(
      screen.getByText(t('personSchedule.status.completed'))
    ).toBeInTheDocument();
    expect(screen.getByText(i18n.formatNumber(3))).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: t('personSchedule.view.past') })
    ).toHaveAttribute('aria-pressed', 'true');
    const past = await screen.findAllByRole('rowheader');
    expect(past[0]).toHaveTextContent('Shift 004');
    expect(
      callsTo(transport, 'Assignment.listPersonSchedule')[1]?.input
    ).toEqual({
      contactId: person.Id,
      range: { startDate: '2026-01-06', endDate: '2027-01-05' },
    });
  });

  it('calls Hours.getHoursTotals through the generated client and shows its answer', async () => {
    const { transport } = setup();
    const area = await screen.findByRole('region', {
      name: t('personSchedule.totals.label'),
    });
    expect(within(area).getByText(i18n.formatNumber(140))).toBeInTheDocument();
    expect(within(area).getByText(i18n.formatNumber(31))).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.getHoursTotals')[0]?.input).toEqual({
      contactIds: [person.Id],
    });
  });

  it('says the totals count approved hours added up each night', async () => {
    // A shift checked out today shows its hours in the list before the
    // nightly rollup counts them, so the totals say what they hold.
    setup();
    const area = await screen.findByRole('region', {
      name: t('personSchedule.totals.label'),
    });
    expect(
      within(area).getByText(t('personSchedule.totals.note'))
    ).toBeInTheDocument();
  });

  it('reads the Contact Id from the address', async () => {
    const transport = createMockTransport({
      handlers: { 'Assignment.listPersonSchedule': () => [SOON] },
    });
    renderRoutes(
      [
        {
          path: `/${route.path}`,
          element: (
            <ApiProvider client={createConsoleClient(transport)}>
              {route.element}
            </ApiProvider>
          ),
        },
      ],
      { route: `/people/${person.Id}/schedule` }
    );
    expect(
      await screen.findByRole('rowheader', { name: /Shift 001/ })
    ).toBeInTheDocument();
    expect(
      callsTo(transport, 'Assignment.listPersonSchedule')[0]?.input
    ).toMatchObject({ contactId: person.Id });
    expect(route.menu).toBeUndefined();
  });

  it('shows the PW_Error_Not_Found message in plain words for an unknown person', async () => {
    setup({
      failures: {
        'Assignment.listPersonSchedule': 'PW_Error_Not_Found',
        'Hours.getHoursTotals': 'PW_Error_Not_Found',
      },
    });
    expect(
      await screen.findByText(t('shared.error.notFound'))
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('region', { name: t('personSchedule.totals.label') })
    ).not.toBeInTheDocument();
    expect(
      screen.getByRole('heading', { name: t('personSchedule.title') })
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Validation message in plain words, and tries again', async () => {
    let fail = true;
    const { transport, user } = setup({
      handlers: {
        'Assignment.listPersonSchedule': () => {
          if (fail) {
            fail = false;
            throw new PwApiError(
              'PW_Error_Validation',
              'Assignment.listPersonSchedule'
            );
          }
          return [SOON];
        },
      },
    });
    expect(
      await screen.findByText(t('shared.error.validation'))
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: t('common.action.retry') })
    );
    expect(
      await screen.findByRole('rowheader', { name: /Shift 001/ })
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Assignment.listPersonSchedule')).toHaveLength(2);
  });

  it('keeps 200 rows usable: paged, sorted, and reachable by keyboard', async () => {
    const rows = Array.from({ length: 200 }, (_, i) =>
      row(200 - i, 7, {
        startsAt: new Date(2027, 1, 1, 0, 200 - i).toISOString(),
      })
    );
    const { user } = setup({
      handlers: { 'Assignment.listPersonSchedule': () => rows },
    });
    expect(
      await screen.findByRole('rowheader', { name: /Shift 001/ })
    ).toBeInTheDocument();
    expect(screen.getAllByRole('rowheader')).toHaveLength(50);
    expect(
      screen.getByText(t('personSchedule.page', { page: 1, pages: 4 }))
    ).toBeInTheDocument();
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('button', { name: t('personSchedule.view.upcoming') })
    );
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('button', { name: t('personSchedule.view.past') })
    );
    await user.click(
      screen.getByRole('button', { name: t('personSchedule.page.next') })
    );
    expect(
      screen.getByRole('rowheader', { name: /Shift 051/ })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });
});

describe('schedule helpers', () => {
  it('builds the Upcoming and Past ranges around today', () => {
    expect(rangeFor('upcoming', today())).toEqual({
      startDate: '2027-01-06',
      endDate: '2028-01-06',
    });
    expect(rangeFor('past', today())).toEqual({
      startDate: '2026-01-06',
      endDate: '2027-01-05',
    });
  });

  it('sorts Upcoming soonest first and Past latest first', () => {
    expect(sortSchedule([LATER, SOON], 'upcoming')[0]).toBe(SOON);
    expect(sortSchedule([CAME, MISSED], 'past')[0]).toBe(MISSED);
    expect(clock(new Date(2027, 0, 9, 14, 30).toISOString())).toBe('14:30');
  });
});
