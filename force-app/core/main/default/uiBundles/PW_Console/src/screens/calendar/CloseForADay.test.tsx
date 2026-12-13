import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type InputOf,
  type LocationSummary,
  type ShiftView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { createTranslator } from '@/i18n';
import { expectNoAxeViolations } from '@/test/axe';
import { shiftFixtures } from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import { CalendarScreen } from './CalendarScreen';
import { closingCount, openPlaces } from './CloseForADay';

const i18n = createTranslator('en', { strict: true });
const { t } = i18n;

// Wednesday, January 6, 2027; Saturday is January 9.
const today = () => new Date(2027, 0, 6);
const SATURDAY = '2027-01-09';
const MAIN_ID = 'a0LPW0000000000001';
const EAST_ID = 'a0LPW0000000000002';

const PLACES: LocationSummary[] = [
  { locationId: 'a0LPW0000000000003', name: 'Old Warehouse', active: false },
  { locationId: MAIN_ID, name: 'Main Warehouse', active: true },
  { locationId: EAST_ID, name: 'Eastside Pantry', active: true },
];

function saturdayShift(
  index: number,
  filled: number,
  overrides: Partial<ShiftView> = {}
): ShiftView {
  const record = shiftFixtures[index % shiftFixtures.length]!;
  return sample('ShiftView', {
    shiftId: `a8XPW${String(index).padStart(10, '0')}AA`,
    roleId: record.PW_Role__c,
    roleName: `Sorter ${index}`,
    startsAt: new Date(2027, 0, 9, 9 + index).toISOString(),
    endsAt: new Date(2027, 0, 9, 10 + index).toISOString(),
    capacity: 6,
    filled,
    openSpots: 6 - filled,
    status: 'Open',
    locationId: MAIN_ID,
    locationName: 'Main Warehouse',
    ...overrides,
  }) as ShiftView;
}

const STORM_SHIFTS = [saturdayShift(1, 1), saturdayShift(2, 2)];

function setup(
  options: MockTransportOptions = {},
  saturday: ShiftView[] = STORM_SHIFTS
) {
  let closed = false;
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listLocations': () => structuredClone(PLACES),
      'ShiftGeneration.listCalendar': () =>
        saturday.map(shift =>
          closed ? { ...shift, status: 'Cancelled' as const } : shift
        ),
      'ShiftGeneration.cancelLocationDay': () => {
        closed = true;
        return {
          shiftsCancelled: saturday.length,
          eventsCancelled: 0,
          peopleNotified: closingCount(saturday).people,
          attendeesNotified: 0,
        };
      },
      ...options.handlers,
    },
  });
  renderWithProviders(
    <CalendarScreen client={createConsoleClient(transport)} today={today} />
  );
  return transport;
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

type User = ReturnType<typeof userEvent.setup>;

async function openBox(user: User) {
  await user.click(
    await screen.findByRole('button', { name: t('calendar.closeDay.open') })
  );
  return screen.findByRole('dialog');
}

async function fill(user: User, reason: string) {
  const box = screen.getByRole('dialog');
  await waitFor(() =>
    expect(
      within(box)
        .getAllByRole('option')
        .map(option => option.textContent)
    ).toContain('Main Warehouse')
  );
  await user.selectOptions(
    within(box).getByLabelText(new RegExp(t('calendar.closeDay.place'))),
    MAIN_ID
  );
  const day = within(box).getByLabelText(
    new RegExp(t('calendar.closeDay.day'))
  );
  await user.clear(day);
  await user.type(day, SATURDAY);
  if (reason) {
    await user.type(
      within(box).getByLabelText(new RegExp(t('calendar.closeDay.reason'))),
      reason
    );
  }
}

const blue = () =>
  within(screen.getByRole('dialog')).getByRole('button', {
    name: t('calendar.closeDay.save'),
  });

const confirmWords = (shifts: number, people: number) =>
  t('calendar.closeDay.confirm', {
    place: 'Main Warehouse',
    day: i18n.formatDate(SATURDAY, 'full'),
    shifts,
    people,
  });

describe('Close for a day (SHF-011)', () => {
  it('offers the active places from listLocations, by name', async () => {
    const user = userEvent.setup();
    const transport = setup();
    const box = await openBox(user);
    await waitFor(() =>
      expect(
        within(box)
          .getAllByRole('option')
          .slice(1)
          .map(option => option.textContent)
      ).toEqual(['Eastside Pantry', 'Main Warehouse'])
    );
    expect(calls(transport, 'ShiftGeneration.listLocations')).toHaveLength(1);
  });

  it('asks once, in words, then closes the day through cancelLocationDay and shows the counts', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await openBox(user);
    await fill(user, 'Ice storm');
    await user.click(blue());
    expect(await screen.findByText(confirmWords(2, 3))).toBeInTheDocument();
    // Nothing is cancelled until the coordinator says yes.
    expect(calls(transport, 'ShiftGeneration.cancelLocationDay')).toHaveLength(
      0
    );
    await user.click(
      screen.getByRole('button', { name: t('calendar.closeDay.yes') })
    );
    expect(
      await screen.findByText(
        t('calendar.closeDay.done', {
          place: 'Main Warehouse',
          day: i18n.formatDate(SATURDAY, 'full'),
          shifts: 2,
          events: 0,
          people: 3,
        })
      )
    ).toBeInTheDocument();
    expect(
      calls(transport, 'ShiftGeneration.cancelLocationDay')[0]?.input
    ).toEqual({
      request: { locationId: MAIN_ID, day: SATURDAY, reason: 'Ice storm' },
    });
    await waitFor(() =>
      expect(screen.getAllByText(t('calendar.status.cancelled'))).toHaveLength(
        2
      )
    );
  });

  it('shows the PW_Error_Validation message next to a blank reason and cancels nothing', async () => {
    const user = userEvent.setup();
    const transport = setup();
    await openBox(user);
    await fill(user, '');
    await user.click(blue());
    expect(
      within(screen.getByRole('dialog')).getByLabelText(
        new RegExp(t('calendar.closeDay.reason'))
      )
    ).toHaveAccessibleDescription(
      expect.stringContaining(t('shared.error.validation'))
    );
    expect(calls(transport, 'ShiftGeneration.cancelLocationDay')).toHaveLength(
      0
    );
  });

  it('puts a PW_Error_Validation answer from the service next to the reason', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'ShiftGeneration.cancelLocationDay': 'PW_Error_Validation' },
    });
    await openBox(user);
    await fill(user, '   x');
    await user.click(blue());
    await user.click(
      await screen.findByRole('button', { name: t('calendar.closeDay.yes') })
    );
    await waitFor(() =>
      expect(
        within(screen.getByRole('dialog')).getByLabelText(
          new RegExp(t('calendar.closeDay.reason'))
        )
      ).toHaveAccessibleDescription(
        expect.stringContaining(t('shared.error.validation'))
      )
    );
  });

  it('shows the PW_Error_Not_Found message in plain words when the place was deleted', async () => {
    const user = userEvent.setup();
    setup({
      failures: { 'ShiftGeneration.cancelLocationDay': 'PW_Error_Not_Found' },
    });
    await openBox(user);
    await fill(user, 'Ice storm');
    await user.click(blue());
    await user.click(
      await screen.findByRole('button', { name: t('calendar.closeDay.yes') })
    );
    expect(
      await within(screen.getByRole('dialog')).findByRole('alert')
    ).toHaveTextContent(t('shared.error.notFound'));
  });

  it('keeps the answers when the coordinator goes back from the question', async () => {
    const user = userEvent.setup();
    setup();
    await openBox(user);
    await fill(user, 'Ice storm');
    await user.click(blue());
    await user.click(
      await screen.findByRole('button', { name: t('calendar.closeDay.back') })
    );
    expect(
      within(screen.getByRole('dialog')).getByLabelText(
        new RegExp(t('calendar.closeDay.reason'))
      )
    ).toHaveValue('Ice storm');
  });

  it('says so when there is no place to close', async () => {
    const user = userEvent.setup();
    setup({
      handlers: { 'ShiftGeneration.listLocations': () => [PLACES[0]!] },
    });
    const box = await openBox(user);
    expect(
      await within(box).findByText(t('calendar.closeDay.noPlaces'))
    ).toBeInTheDocument();
  });

  it('shows the counts for a place with 200 people on its shifts and stays usable', async () => {
    const user = userEvent.setup();
    const busy = Array.from({ length: 40 }, (_, i) => saturdayShift(i, 5));
    const transport = setup({}, busy);
    await openBox(user);
    await fill(user, 'Ice storm');
    await user.click(blue());
    expect(await screen.findByText(confirmWords(40, 200))).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: t('calendar.closeDay.yes') })
    );
    await waitFor(() =>
      expect(
        calls(transport, 'ShiftGeneration.cancelLocationDay')
      ).toHaveLength(1)
    );
    expect(
      await screen.findByText(
        t('calendar.closeDay.done', {
          place: 'Main Warehouse',
          day: i18n.formatDate(SATURDAY, 'full'),
          shifts: 40,
          events: 0,
          people: 200,
        })
      )
    ).toBeInTheDocument();
  });

  it('works with the keyboard alone, and axe finds nothing', async () => {
    const user = userEvent.setup();
    const transport = setup();
    const open = await screen.findByRole('button', {
      name: t('calendar.closeDay.open'),
    });
    open.focus();
    await user.keyboard('{Enter}');
    const box = await screen.findByRole('dialog');
    await fill(user, 'Ice storm');
    blue().focus();
    expect(blue()).toHaveFocus();
    await expectNoAxeViolations(box);
    await user.keyboard('{Enter}');
    const yes = await screen.findByRole('button', {
      name: t('calendar.closeDay.yes'),
    });
    yes.focus();
    await expectNoAxeViolations(screen.getByRole('dialog'));
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(
        calls(transport, 'ShiftGeneration.cancelLocationDay')
      ).toHaveLength(1)
    );
    const request = (
      calls(transport, 'ShiftGeneration.cancelLocationDay')[0]
        ?.input as InputOf<'ShiftGeneration.cancelLocationDay'>
    ).request;
    expect(request.day).toBe(SATURDAY);
  });

  it('counts only shifts not yet cancelled, and leaves out closed places', () => {
    expect(
      closingCount([
        saturdayShift(1, 2),
        saturdayShift(2, 4, { status: 'Cancelled' }),
      ])
    ).toEqual({ shifts: 1, people: 2 });
    expect(openPlaces(PLACES).map(place => place.name)).toEqual([
      'Eastside Pantry',
      'Main Warehouse',
    ]);
  });
});
