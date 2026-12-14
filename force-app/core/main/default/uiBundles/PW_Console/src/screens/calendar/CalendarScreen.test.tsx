import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type ProgramView,
  type ShiftView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { programFixtures, roleFixtures, shiftFixtures } from '@/test/fixtures';
import { CalendarScreen } from './CalendarScreen';
import {
  CALENDAR_PAGE_SIZE,
  clock,
  minutesBetween,
  toDateTime,
  weekRange,
  weekStart,
  wholeNumber,
} from './calendarWeek';
import { route } from './route';

const i18n = createTranslator('en', { strict: true });
const { t } = i18n;

// Wednesday, January 6, 2027; its week starts Monday, January 4.
const today = () => new Date(2027, 0, 6);
const program = programFixtures[0]!;
const role = roleFixtures[0]!;

/** A shift on the fixture week, at local hours, built from a shift fixture. */
function shiftView(index: number, overrides: Partial<ShiftView> = {}) {
  const record = shiftFixtures[index % shiftFixtures.length]!;
  const day = 4 + (index % 7);
  return sample('ShiftView', {
    shiftId: `a8XPW${String(index).padStart(10, '0')}AA`,
    roleId: record.PW_Role__c,
    roleName: role.Name,
    programName: program.Name,
    startsAt: new Date(2027, 0, day, 9).toISOString(),
    endsAt: new Date(2027, 0, day, 12).toISOString(),
    capacity: record.PW_Capacity__c ?? 6,
    filled: record.PW_Filled__c ?? 0,
    openSpots: record.PW_Open_Spots__c ?? 6,
    status: 'Open',
    locationName: 'Main Warehouse',
    ...overrides,
  }) as ShiftView;
}

const SAT_SORT = shiftView(5, { roleName: 'Sorter', capacity: 6, filled: 2 });
const MON_SORT = shiftView(0, { roleName: 'Sorter', capacity: 6, filled: 0 });

function setup(
  options: MockTransportOptions = {},
  shifts = [MON_SORT, SAT_SORT]
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listCalendar': () => shifts,
      'ShiftGeneration.listPrograms': () => [
        sample('ProgramView', {
          programId: program.Id,
          name: program.Name,
          roles: [
            {
              roleId: role.Id,
              name: role.Name,
              visibility: 'Same as Program',
              kind: 'Shift',
            },
          ],
        }) as ProgramView,
      ],
      ...options.handlers,
    },
  });
  renderWithProviders(
    <CalendarScreen client={createConsoleClient(transport)} today={today} />
  );
  return { transport, user: userEvent.setup() };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

/** Picks shifts by their checkbox's read-aloud name. */
async function pick(
  user: ReturnType<typeof userEvent.setup>,
  ...shifts: ShiftView[]
) {
  for (const shift of shifts) {
    const when = t('calendar.row.when', {
      day: i18n.formatDate(new Date(shift.startsAt), 'full'),
      time: i18n.formatTimeRange(clock(shift.startsAt), clock(shift.endsAt)),
    });
    await user.click(
      await screen.findByRole('checkbox', {
        name: t('calendar.row.pick', { shift: shift.roleName, when }),
      })
    );
  }
}

describe('the Calendar', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <CalendarScreen client={createConsoleClient(transport)} today={today} />
    );
    expect(
      screen.getByRole('heading', { level: 1, name: t('calendar.title') })
    ).toBeInTheDocument();
    expect(await screen.findByText(t('calendar.status.open'))).toBeVisible();
  });

  it('calls ShiftGeneration.listCalendar for the week and shows its answer', async () => {
    const { transport } = setup();
    expect(
      await screen.findAllByText(
        t('calendar.row.filled', { filled: 2, capacity: 6 })
      )
    ).toHaveLength(1);
    expect(
      callsTo(transport, 'ShiftGeneration.listCalendar')[0]?.input
    ).toEqual({
      query: {
        range: { startDate: '2027-01-04', endDate: '2027-01-10' },
        programIds: [],
        locationIds: [],
      },
    });
    expect(screen.getByRole('table')).toHaveAccessibleName(
      t('calendar.week.caption', {
        start: i18n.formatDate(new Date(2027, 0, 4)),
        end: i18n.formatDate(new Date(2027, 0, 10)),
      })
    );
    await expectNoAxeViolations();
  });

  it('moves a week back, a week ahead, and back to this week', async () => {
    const { transport, user } = setup();
    await screen.findByText(
      t('calendar.row.filled', { filled: 2, capacity: 6 })
    );
    await user.click(
      screen.getByRole('button', { name: t('calendar.week.next') })
    );
    await user.click(
      screen.getByRole('button', { name: t('calendar.week.previous') })
    );
    await user.click(
      screen.getByRole('button', { name: t('calendar.week.previous') })
    );
    await user.click(
      screen.getByRole('button', { name: t('calendar.week.today') })
    );
    await waitFor(() =>
      expect(
        callsTo(transport, 'ShiftGeneration.listCalendar').map(
          c =>
            (c.input as { query: { range: { startDate: string } } }).query.range
              .startDate
        )
      ).toEqual([
        '2027-01-04',
        '2027-01-11',
        '2027-01-04',
        '2026-12-28',
        '2027-01-04',
      ])
    );
  });

  it('shows a cancelled shift in words, not only by color, and lets no one pick it', async () => {
    setup({}, [shiftView(1, { status: 'Cancelled' })]);
    expect(
      await screen.findByText(t('calendar.status.cancelled'))
    ).toBeVisible();
    expect(screen.getByRole('checkbox')).toBeDisabled();
    expect(
      screen.queryByRole('button', { name: /^Change / })
    ).not.toBeInTheDocument();
  });

  it('says so when the week is empty, and offers the next step', async () => {
    setup({}, []);
    expect(await screen.findByText(t('calendar.empty'))).toBeVisible();
    expect(screen.getByText(t('calendar.empty.next'))).toBeVisible();
    expect(
      screen.getByRole('link', { name: t('calendar.empty.schedule') })
    ).toHaveAttribute('href', '/schedules/new');
    const adds = screen.getAllByRole('button', {
      name: t('calendar.action.add'),
    });
    expect(adds).toHaveLength(2);
    expect(adds.filter(b => b.dataset.pwAction === 'go')).toHaveLength(1);
  });

  it('explains the page in three steps under the intro', async () => {
    setup({}, []);
    const how = screen.getByRole('region', { name: t('calendar.how.title') });
    expect(within(how).getAllByRole('listitem')).toHaveLength(3);
  });

  it('shows the PW_Error_Validation message in plain words when the list fails', async () => {
    setup({
      failures: { 'ShiftGeneration.listCalendar': 'PW_Error_Validation' },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      t('shared.error.validation')
    );
  });

  it('keeps 200 rows usable: sorted, 50 a page, and paged by keyboard', async () => {
    const many = Array.from({ length: 200 }, (_, i) =>
      shiftView(i, {
        startsAt: new Date(2027, 0, 4 + (i % 7), 6 + (i % 12)).toISOString(),
        endsAt: new Date(2027, 0, 4 + (i % 7), 7 + (i % 12)).toISOString(),
      })
    ).reverse();
    setup({}, many);
    await screen.findByText(t('calendar.page', { page: 1, pages: 4 }));
    const checkboxes = () => screen.getAllByRole('checkbox');
    expect(checkboxes()).toHaveLength(CALENDAR_PAGE_SIZE);
    const firstRow = screen.getAllByRole('row')[1]!;
    expect(firstRow).toHaveTextContent(
      i18n.formatDate(new Date(2027, 0, 4), 'full')
    );
    const later = screen.getByRole('button', { name: t('calendar.page.next') });
    later.focus();
    const user = userEvent.setup();
    await user.keyboard('{Enter}{Enter}{Enter}');
    expect(
      screen.getByText(t('calendar.page', { page: 4, pages: 4 }))
    ).toBeVisible();
    expect(later).toBeDisabled();
    expect(checkboxes()).toHaveLength(CALENDAR_PAGE_SIZE);
  });
});

describe('changing a shift', () => {
  it('calls ShiftGeneration.updateShifts with only what changed and shows its answer', async () => {
    const { transport, user } = setup({
      handlers: {
        'ShiftGeneration.updateShifts': () => [{ ...SAT_SORT, capacity: 8 }],
      },
    });
    const change = await screen.findAllByRole('button', {
      name: /^Change Sorter/,
    });
    await user.click(change[1]!);
    const dialog = await screen.findByRole('dialog');
    const startBox = within(dialog).getByLabelText(t('calendar.field.start'));
    await user.clear(startBox);
    await user.type(startBox, '10:00');
    const endBox = within(dialog).getByLabelText(t('calendar.field.end'));
    await user.clear(endBox);
    await user.type(endBox, '13:00');
    const spots = within(dialog).getByLabelText(t('calendar.field.spots'));
    await user.clear(spots);
    await user.type(spots, '8');
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.edit.save') })
    );
    expect(await screen.findByText(t('calendar.edit.saved'))).toBeVisible();
    expect(
      callsTo(transport, 'ShiftGeneration.updateShifts')[0]?.input
    ).toEqual({
      change: {
        shiftIds: [SAT_SORT.shiftId],
        moveMinutes: 60,
        newDurationMinutes: null,
        capacity: 8,
      },
    });
    expect(callsTo(transport, 'ShiftGeneration.listCalendar')).toHaveLength(2);
  });

  it.each([
    [
      'PW_Error_Shf_Capacity_Below_Filled',
      'shiftGeneration.error.capacityBelowFilled',
    ],
    ['PW_Error_Shf_Ends_Before_Start', 'shiftGeneration.error.endsBeforeStart'],
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
  ] as const)(
    'shows the %s message in plain words in the dialog',
    async (label, key) => {
      const { user } = setup({
        failures: { 'ShiftGeneration.updateShifts': label },
      });
      await user.click(
        (await screen.findAllByRole('button', { name: /^Change Sorter/ }))[0]!
      );
      const dialog = await screen.findByRole('dialog');
      const spots = within(dialog).getByLabelText(t('calendar.field.spots'));
      await user.clear(spots);
      await user.type(spots, '4');
      await user.click(
        within(dialog).getByRole('button', { name: t('calendar.edit.save') })
      );
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        t(key)
      );
      expect(spots).toHaveValue('4');
    }
  );

  it('catches a shift that ends before it starts without calling the service', async () => {
    const { transport, user } = setup();
    await user.click(
      (await screen.findAllByRole('button', { name: /^Change Sorter/ }))[0]!
    );
    const dialog = await screen.findByRole('dialog');
    const endBox = within(dialog).getByLabelText(t('calendar.field.end'));
    await user.clear(endBox);
    await user.type(endBox, '08:00');
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.edit.save') })
    );
    expect(
      within(dialog).getByText(t('shiftGeneration.error.endsBeforeStart'))
    ).toBeVisible();
    expect(callsTo(transport, 'ShiftGeneration.updateShifts')).toEqual([]);
  });
});

describe('adding a shift', () => {
  async function openAdd(user: ReturnType<typeof userEvent.setup>) {
    await screen.findAllByRole('row');
    await user.click(
      screen.getByRole('button', { name: t('calendar.action.add') })
    );
    const dialog = await screen.findByRole('dialog');
    await within(dialog).findByRole('option', {
      name: t('calendar.add.roleOption', {
        program: program.Name,
        role: role.Name,
      }),
    });
    return dialog;
  }

  it('calls ShiftGeneration.createShift through the generated client and shows its answer', async () => {
    const { transport, user } = setup();
    const dialog = await openAdd(user);
    await user.selectOptions(
      within(dialog).getByLabelText(t('calendar.add.role')),
      role.Id
    );
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.add.save') })
    );
    expect(await screen.findByText(t('calendar.edit.saved'))).toBeVisible();
    expect(callsTo(transport, 'ShiftGeneration.createShift')[0]?.input).toEqual(
      {
        draft: {
          roleId: role.Id,
          startsAt: toDateTime('2027-01-04', '09:00'),
          endsAt: toDateTime('2027-01-04', '12:00'),
          capacity: 6,
          visibility: 'Same as Role',
        },
      }
    );
  });

  it('asks for a role before it calls the service', async () => {
    const { transport, user } = setup();
    const dialog = await openAdd(user);
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.add.save') })
    );
    expect(
      within(dialog).getByText(t('calendar.field.required'))
    ).toBeVisible();
    expect(callsTo(transport, 'ShiftGeneration.createShift')).toEqual([]);
  });

  it.each([
    ['PW_Error_Shf_Ends_Before_Start', 'shiftGeneration.error.endsBeforeStart'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows the %s message in plain words in the dialog',
    async (label, key) => {
      const { user } = setup({
        failures: { 'ShiftGeneration.createShift': label },
      });
      const dialog = await openAdd(user);
      await user.selectOptions(
        within(dialog).getByLabelText(t('calendar.add.role')),
        role.Id
      );
      await user.click(
        within(dialog).getByRole('button', { name: t('calendar.add.save') })
      );
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        t(key)
      );
    }
  );

  it('says to add a program first when there are no roles', async () => {
    const { user } = setup({
      handlers: { 'ShiftGeneration.listPrograms': () => [] },
    });
    await screen.findAllByRole('row');
    await user.click(
      screen.getByRole('button', { name: t('calendar.action.add') })
    );
    expect(await screen.findByText(t('calendar.add.noRoles'))).toBeVisible();
    expect(
      screen.getByRole('button', { name: t('calendar.add.save') })
    ).toBeDisabled();
  });
});

describe('copying and cancelling picked shifts', () => {
  it('calls ShiftGeneration.copyShifts for the picked shifts and shows its answer', async () => {
    const { transport, user } = setup({
      handlers: {
        'ShiftGeneration.copyShifts': () => [shiftView(20), shiftView(21)],
      },
    });
    await pick(user, MON_SORT, SAT_SORT);
    expect(screen.getByText(i18n.plural('calendar.picked', 2))).toBeVisible();
    await user.click(
      screen.getByRole('button', { name: t('calendar.action.copy') })
    );
    const dialog = await screen.findByRole('dialog');
    const weeks = within(dialog).getByLabelText(t('calendar.copy.weeks'));
    await user.clear(weeks);
    await user.type(weeks, '2');
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.copy.save') })
    );
    expect(
      await screen.findByText(i18n.plural('calendar.copy.done', 2))
    ).toBeVisible();
    expect(callsTo(transport, 'ShiftGeneration.copyShifts')[0]?.input).toEqual({
      request: {
        sourceShiftIds: [MON_SORT.shiftId, SAT_SORT.shiftId],
        offsetDays: 14,
        copies: 1,
      },
    });
    expect(
      screen.queryByText(i18n.plural('calendar.picked', 2))
    ).not.toBeInTheDocument();
  });

  it.each([
    ['PW_Error_Shf_Too_Many_Shifts', 'shiftGeneration.error.tooManyShifts'],
    ['PW_Error_Too_Many', 'shared.error.tooMany'],
  ] as const)(
    'shows the %s message in plain words in the copy dialog',
    async (label, key) => {
      const { user } = setup({
        failures: { 'ShiftGeneration.copyShifts': label },
      });
      await pick(user, MON_SORT);
      await user.click(
        screen.getByRole('button', { name: t('calendar.action.copy') })
      );
      const dialog = await screen.findByRole('dialog');
      await user.click(
        within(dialog).getByRole('button', { name: t('calendar.copy.save') })
      );
      expect(await within(dialog).findByRole('alert')).toHaveTextContent(
        t(key)
      );
    }
  );

  it('calls ShiftGeneration.cancelShifts with the reason and shows who was told', async () => {
    const { transport, user } = setup({
      handlers: {
        'ShiftGeneration.cancelShifts': () =>
          sample('CancelOutcome', { shiftsCancelled: 1, peopleNotified: 2 }),
      },
    });
    await pick(user, SAT_SORT);
    await user.click(
      screen.getByRole('button', { name: t('calendar.action.cancel') })
    );
    const dialog = await screen.findByRole('dialog');
    const save = within(dialog).getByRole('button', {
      name: t('calendar.cancel.save'),
    });
    await user.click(save);
    expect(
      within(dialog).getByText(t('calendar.field.required'))
    ).toBeVisible();
    await user.type(
      within(dialog).getByLabelText(t('calendar.cancel.reason')),
      'The truck broke down.'
    );
    await user.click(save);
    expect(
      await screen.findByText(
        t('calendar.cancel.done', { shifts: 1, people: 2 })
      )
    ).toBeVisible();
    expect(callsTo(transport, 'ShiftGeneration.cancelShifts')).toEqual([
      {
        key: 'ShiftGeneration.cancelShifts',
        input: {
          request: {
            shiftIds: [SAT_SORT.shiftId],
            reason: 'The truck broke down.',
            offerAlternatives: true,
          },
        },
      },
    ]);
  });

  it('shows the PW_Error_Too_Many message in plain words in the cancel dialog', async () => {
    const { user } = setup({
      failures: { 'ShiftGeneration.cancelShifts': 'PW_Error_Too_Many' },
    });
    await pick(user, SAT_SORT);
    await user.click(
      screen.getByRole('button', { name: t('calendar.action.cancel') })
    );
    const dialog = await screen.findByRole('dialog');
    await user.type(
      within(dialog).getByLabelText(t('calendar.cancel.reason')),
      'Snow'
    );
    await user.click(
      within(dialog).getByRole('button', { name: t('calendar.cancel.save') })
    );
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(
      t('shared.error.tooMany')
    );
  });

  it('works by keyboard alone, with no axe findings in the dialog', async () => {
    const { user } = setup();
    await screen.findAllByRole('row');
    const box = screen.getAllByRole('checkbox')[0]!;
    box.focus();
    await user.keyboard(' ');
    expect(box).toBeChecked();
    const copy = screen.getByRole('button', {
      name: t('calendar.action.copy'),
    });
    copy.focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    expect(dialog).toContainElement(document.activeElement as HTMLElement);
    await expectNoAxeViolations();
    await user.keyboard('{Escape}');
    await waitFor(() =>
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
    );
    expect(copy).toHaveFocus();
  });
});

describe('calendar helpers and route', () => {
  it('starts weeks on Monday', () => {
    expect(weekStart(new Date(2027, 0, 10))).toEqual(new Date(2027, 0, 4));
    expect(weekStart(new Date(2027, 0, 4))).toEqual(new Date(2027, 0, 4));
    expect(weekRange(new Date(2027, 0, 4))).toEqual({
      startDate: '2027-01-04',
      endDate: '2027-01-10',
    });
  });

  it('reads numbers and times', () => {
    expect(wholeNumber('6')).toBe(6);
    expect(wholeNumber('0')).toBeNull();
    expect(wholeNumber('2.5')).toBeNull();
    expect(minutesBetween('09:00', '12:30')).toBe(210);
  });

  it('puts the Calendar under Shifts in the menu at #/calendar', () => {
    expect(route.path).toBe('calendar');
    expect(route.menu).toMatchObject({
      section: 'shifts',
      labelKey: 'calendar.menu',
    });
  });
});
