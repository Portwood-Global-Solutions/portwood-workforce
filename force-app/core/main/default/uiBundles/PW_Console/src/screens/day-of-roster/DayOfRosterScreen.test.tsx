import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type AssignmentStatus,
  type AssignmentView,
  type ShiftView,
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
import { CLOSE_OUT_WIZARD_ID, localDay } from './dayOfRoster';
import { DayOfRosterScreen } from './DayOfRosterScreen';
import { route } from './route';

const SHIFT_ID = 'a0PPW0000000000001';
const TOMORROW_ID = 'a0PPW0000000000002';

function at(hour: number, dayOffset = 0): string {
  const date = new Date();
  date.setDate(date.getDate() + dayOffset);
  date.setHours(hour, 0, 0, 0);
  return date.toISOString();
}

function shift(overrides: Partial<ShiftView> = {}): ShiftView {
  return sample('ShiftView', {
    shiftId: SHIFT_ID,
    roleName: 'Food Sort',
    startsAt: at(9),
    endsAt: at(12),
    ...overrides,
  }) as ShiftView;
}

function person(
  n: number,
  contactName: string,
  status: AssignmentStatus = 'Confirmed'
): AssignmentView {
  return sample('AssignmentView', {
    assignmentId: `a0BPW${String(n).padStart(13, '0')}`,
    shiftId: SHIFT_ID,
    contactId: `003PW${String(n).padStart(13, '0')}`,
    contactName,
    status,
    hours: null,
    checkedInAt: null,
    checkedOutAt: null,
  }) as AssignmentView;
}

const THREE = [
  person(1, 'Ana Ruiz'),
  person(2, 'Ben Okafor'),
  person(3, 'Dee Park'),
];

const ROSTER_ACTION_STATUS = {
  CheckIn: 'Checked In',
  CheckOut: 'Completed',
  NoShow: 'No Show',
  Undo: 'Confirmed',
} as const;

function setup(
  options: MockTransportOptions & {
    roster?: AssignmentView[];
    shifts?: ShiftView[];
    adapters?: WizardAdapters;
    route?: string;
  } = {}
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listCalendar': () => options.shifts ?? [shift()],
      'Assignment.listShiftRoster': () => options.roster ?? THREE,
      'Hours.applyRosterActions': ({ actions }) =>
        actions.map(a => ({
          assignmentId: a.assignmentId,
          status: ROSTER_ACTION_STATUS[a.action],
          checkedInAt: a.at,
          hours: a.action === 'CheckOut' ? 3 : null,
          errorKey: null,
        })),
      'Hours.addWalkIn': ({ request }) => ({
        contactId: '003PW0000000000099',
        assignmentId: 'a0BPW0000000000099',
        waiverNeeded: false,
        matchedExisting: Boolean(request.email),
      }),
      'Hours.closeOutShift': ({ request }) => ({
        shiftId: request.shiftId,
        completed: request.attendedAssignmentIds.length,
        noShows: request.noShowAssignmentIds.length,
        hoursRecorded: 3 * request.attendedAssignmentIds.length,
        thankYousQueued: request.attendedAssignmentIds.length,
      }),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<DayOfRosterScreen client={client} />, {
    wizardAdapters: options.adapters,
    route: options.route ?? '/today',
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const rowOf = (name: string) =>
  screen.getByRole('rowheader', { name }).closest('tr') as HTMLElement;

/** A saved close-out for today's shift, as Home opens it (#/today?draft=d1). */
function withDraft(): WizardAdapters {
  return createMockWizardAdapters({
    drafts: createMemoryDraftAdapter({
      seed: [
        {
          draftId: 'd1',
          wizardId: CLOSE_OUT_WIZARD_ID,
          stepId: 'came',
          stepNumber: 1,
          title: 'Food Sort',
          answers: { shiftId: SHIFT_ID, day: localDay() },
        },
      ],
    }),
  });
}

describe('Today, the day-of roster (HRS-004)', () => {
  it('is a menu task under Hours at #/today that opens close-out drafts', () => {
    expect(route.path).toBe('today');
    expect(route.menu).toMatchObject({
      section: 'hours',
      labelKey: 'dayOfRoster.title',
    });
    expect(route.wizardIds).toEqual([CLOSE_OUT_WIZARD_ID]);
  });

  it("asks listCalendar for today's shifts and shows the first one's roster by name", async () => {
    const { transport } = setup({
      roster: [
        person(2, 'Ben Okafor'),
        person(1, 'Ana Ruiz'),
        person(4, 'Cy Waits', 'Waitlisted'),
      ],
    });
    await screen.findByRole('rowheader', { name: 'Ana Ruiz' });
    const today = localDay();
    expect(calls(transport, 'ShiftGeneration.listCalendar')[0]?.input).toEqual({
      query: {
        range: { startDate: today, endDate: today },
        programIds: [],
        locationIds: [],
      },
    });
    expect(calls(transport, 'Assignment.listShiftRoster')[0]?.input).toEqual({
      shiftId: SHIFT_ID,
    });
    const names = screen
      .getAllByRole('rowheader')
      .map(cell => cell.textContent);
    expect(names).toEqual(['Ana Ruiz', 'Ben Okafor']);
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent(
      en['dayOfRoster.title']
    );
  });

  it('staff check in three and close out: 3 came, 0 did not, 9 hours, 3 thank-yous', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    for (const name of ['Ana Ruiz', 'Ben Okafor', 'Dee Park']) {
      const button = await screen.findByRole('button', {
        name: `Check in ${name}`,
      });
      await user.click(button);
      await waitFor(() =>
        expect(
          within(rowOf(name)).getByText(en['dayOfRoster.status.checkedIn'])
        ).toBeInTheDocument()
      );
    }
    const taps = calls(transport, 'Hours.applyRosterActions');
    expect(taps).toHaveLength(3);
    expect(taps[0]?.input).toMatchObject({
      actions: [{ assignmentId: THREE[0]?.assignmentId, action: 'CheckIn' }],
    });

    await user.click(
      screen.getByRole('button', { name: en['dayOfRoster.closeOut.open'] })
    );
    // Everyone was checked in, so the wizard starts at the note.
    await screen.findByRole('heading', {
      name: en['dayOfRoster.closeOut.note.question'],
    });
    await user.click(screen.getByRole('button', { name: /next|continue/i }));
    expect(
      await screen.findByText('3 people came. Their hours are saved.')
    ).toBeInTheDocument();
    expect(screen.getByText('0 people did not come.')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /publish/i }));

    expect(
      await screen.findByText(
        'Shift closed out: 3 came, 0 did not come, 9 hours saved, 3 thank-you emails sent.'
      )
    ).toBeInTheDocument();
    expect(calls(transport, 'Hours.closeOutShift')[0]?.input).toEqual({
      request: {
        shiftId: SHIFT_ID,
        attendedAssignmentIds: THREE.map(p => p.assignmentId),
        noShowAssignmentIds: [],
        leftEarly: [],
        thankYouNote: null,
      },
    });

    await user.click(
      screen.getByRole('button', { name: en['dayOfRoster.closeOut.back'] })
    );
    expect(
      await screen.findByRole('heading', { name: en['dayOfRoster.title'] })
    ).toBeInTheDocument();
  });

  it('checks out, marks no-shows, and undoes through applyRosterActions', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      roster: [
        person(1, 'Ana Ruiz', 'Checked In'),
        person(2, 'Ben Okafor'),
        person(3, 'Dee Park', 'No Show'),
      ],
    });
    await user.click(
      await screen.findByRole('button', { name: 'Check out Ana Ruiz' })
    );
    await user.click(
      screen.getByRole('button', { name: 'Ben Okafor did not come' })
    );
    await user.click(screen.getByRole('button', { name: 'Undo for Dee Park' }));
    await waitFor(() =>
      expect(calls(transport, 'Hours.applyRosterActions')).toHaveLength(3)
    );
    expect(
      calls(transport, 'Hours.applyRosterActions').map(
        call =>
          (call.input as { actions: { action: string }[] }).actions[0]?.action
      )
    ).toEqual(['CheckOut', 'NoShow', 'Undo']);
    await waitFor(() =>
      expect(
        within(rowOf('Ana Ruiz')).getByText(en['dayOfRoster.status.completed'])
      ).toBeInTheDocument()
    );
    expect(within(rowOf('Ana Ruiz')).getByText('3')).toBeInTheDocument();
    expect(
      within(rowOf('Dee Park')).getByText(en['dayOfRoster.status.confirmed'])
    ).toBeInTheDocument();
  });

  it('adds a walk-in found by email as an existing person', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await user.click(
      await screen.findByRole('button', { name: en['dayOfRoster.walkIn.open'] })
    );
    const dialog = await screen.findByRole('dialog');
    await user.type(
      within(dialog).getByLabelText(en['dayOfRoster.walkIn.firstName'], {
        exact: false,
      }),
      'Rosa'
    );
    await user.type(
      within(dialog).getByLabelText(en['dayOfRoster.walkIn.lastName'], {
        exact: false,
      }),
      'Diaz'
    );
    await user.type(
      within(dialog).getByLabelText(en['dayOfRoster.walkIn.email'], {
        exact: false,
      }),
      'rosa.diaz@example.org'
    );
    await user.click(
      within(dialog).getByRole('button', {
        name: en['dayOfRoster.walkIn.save'],
      })
    );
    expect(
      await screen.findByText('We found Rosa Diaz on file and checked them in.')
    ).toBeInTheDocument();
    expect(calls(transport, 'Hours.addWalkIn')[0]?.input).toEqual({
      request: {
        shiftId: SHIFT_ID,
        firstName: 'Rosa',
        lastName: 'Diaz',
        email: 'rosa.diaz@example.org',
        phone: null,
      },
    });
    await waitFor(() =>
      expect(calls(transport, 'Assignment.listShiftRoster')).toHaveLength(2)
    );
  });

  it('asks for a name before adding a walk-in, and shows a refused walk-in in plain words', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      failures: { 'Hours.addWalkIn': 'PW_Error_Validation' },
    });
    await user.click(
      await screen.findByRole('button', { name: en['dayOfRoster.walkIn.open'] })
    );
    const dialog = await screen.findByRole('dialog');
    const save = within(dialog).getByRole('button', {
      name: en['dayOfRoster.walkIn.save'],
    });
    await user.click(save);
    expect(
      await within(dialog).findByText(en['dayOfRoster.walkIn.required'])
    ).toBeInTheDocument();
    expect(calls(transport, 'Hours.addWalkIn')).toHaveLength(0);
    await user.type(
      within(dialog).getByLabelText(en['dayOfRoster.walkIn.firstName'], {
        exact: false,
      }),
      'Sam'
    );
    await user.type(
      within(dialog).getByLabelText(en['dayOfRoster.walkIn.lastName'], {
        exact: false,
      }),
      'Lee'
    );
    await user.click(save);
    expect(
      await within(dialog).findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it("refuses to close out tomorrow's shift with the not-today message", async () => {
    const user = userEvent.setup();
    setup({
      shifts: [
        shift({ shiftId: TOMORROW_ID, startsAt: at(9, 1), endsAt: at(12, 1) }),
      ],
      roster: [person(1, 'Ana Ruiz', 'Checked In')],
      failures: { 'Hours.closeOutShift': 'PW_Error_Hrs_Shift_Not_Today' },
    });
    await user.click(
      await screen.findByRole('button', {
        name: en['dayOfRoster.closeOut.open'],
      })
    );
    await screen.findByRole('heading', {
      name: en['dayOfRoster.closeOut.note.question'],
    });
    await user.click(screen.getByRole('button', { name: /next|continue/i }));
    await user.click(await screen.findByRole('button', { name: /publish/i }));
    expect(
      await screen.findByText(en['hours.error.shiftNotToday'])
    ).toBeInTheDocument();
    expect(
      screen.getAllByRole('alert').map(alert => alert.textContent)
    ).toContainEqual(
      expect.stringContaining(en['dayOfRoster.closeOut.failed'])
    );
  });

  it.each([
    ['PW_Error_Hrs_Not_Checked_In', 'hours.error.notCheckedIn'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)('shows a refused row (%s) in plain words', async (label, key) => {
    const user = userEvent.setup();
    setup({
      roster: [person(1, 'Ana Ruiz', 'Checked In')],
      handlers: {
        'Hours.applyRosterActions': ({ actions }) =>
          actions.map(a => ({
            assignmentId: a.assignmentId,
            status: 'Checked In' as const,
            errorKey: label,
          })),
      },
    });
    await user.click(
      await screen.findByRole('button', { name: 'Check out Ana Ruiz' })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
    expect(
      within(rowOf('Ana Ruiz')).getByText(en['dayOfRoster.status.checkedIn'])
    ).toBeInTheDocument();
  });

  it('shows a failed call, such as too many at once, in plain words', async () => {
    const user = userEvent.setup();
    setup({ failures: { 'Hours.applyRosterActions': 'PW_Error_Too_Many' } });
    await user.click(
      await screen.findByRole('button', { name: 'Check in Ana Ruiz' })
    );
    await waitFor(() =>
      expect(
        screen
          .getAllByRole('alert')
          .map(a => a.textContent)
          .join(' ')
      ).toContain(en['shared.error.tooMany'])
    );
  });

  it('pages 200 people 25 at a time, sorted by name, with the keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      person(i + 1, `Person ${String(200 - i).padStart(3, '0')}`)
    );
    setup({ roster: many });
    await screen.findByRole('rowheader', { name: 'Person 001' });
    expect(screen.getAllByRole('rowheader')).toHaveLength(25);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const next = screen.getByRole('button', {
      name: en['dayOfRoster.roster.next'],
    });
    next.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(screen.getAllByRole('rowheader')[0]).toHaveTextContent('Person 026');
  });

  it('says when a day has no shifts', async () => {
    setup({ shifts: [] });
    expect(
      await screen.findByText(en['dayOfRoster.shift.none'])
    ).toBeInTheDocument();
  });

  it('says what to do next when a day has no shifts', async () => {
    setup({ shifts: [] });
    expect(
      await screen.findByText(en['dayOfRoster.shift.noneNext'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: en['dayOfRoster.shift.openCalendar'] })
    ).toHaveAttribute('href', expect.stringContaining('calendar'));
  });

  it('offers Add walk-in when nobody is on the shift', async () => {
    const user = userEvent.setup();
    setup({ roster: [] });
    await screen.findByText(en['dayOfRoster.roster.empty']);
    const table = screen.getByRole('table');
    await user.click(
      within(table).getByRole('button', { name: en['dayOfRoster.walkIn.open'] })
    );
    expect(await screen.findByRole('dialog')).toBeInTheDocument();
  });

  it('keeps one blue button: row buttons are plain, short, and name the person aloud', async () => {
    setup();
    const checkIn = await screen.findByRole('button', {
      name: 'Check in Ana Ruiz',
    });
    expect(checkIn).toHaveTextContent(/^Check in$/);
    expect(checkIn).toHaveAttribute('data-pw-action', 'plain');
    expect(document.querySelectorAll('[data-pw-action="go"]')).toHaveLength(1);
  });

  it('shows How Today works as three steps, in order', async () => {
    setup();
    const guide = await screen.findByRole('region', {
      name: en['dayOfRoster.guide.title'],
    });
    expect(
      within(guide)
        .getAllByRole('listitem')
        .map(item => item.textContent)
    ).toEqual([
      en['dayOfRoster.guide.pick'],
      en['dayOfRoster.guide.checkIn'],
      en['dayOfRoster.guide.closeOut'],
    ]);
  });

  it('shows the day above the title', async () => {
    setup();
    const title = await screen.findByRole('heading', {
      level: 1,
      name: en['dayOfRoster.title'],
    });
    expect(title.previousElementSibling).toHaveClass('pw-page__eyebrow');
    expect(title.previousElementSibling?.textContent).toMatch(/\d{4}/);
  });

  it('counts who is expected, here, done, and missed', async () => {
    setup({
      roster: [
        person(1, 'Ana Ruiz', 'Checked In'),
        person(2, 'Ben Okafor'),
        person(3, 'Dee Park', 'No Show'),
        person(4, 'Eve Long', 'Completed'),
        person(5, 'Fay Moss'),
      ],
    });
    const summary = await screen.findByRole('list', {
      name: en['dayOfRoster.summary.label'],
    });
    const counts = within(summary)
      .getAllByRole('listitem')
      .map(item => item.textContent);
    expect(counts).toEqual([
      `2${en['dayOfRoster.summary.expected']}`,
      `1${en['dayOfRoster.summary.here']}`,
      `1${en['dayOfRoster.summary.done']}`,
      `1${en['dayOfRoster.summary.missed']}`,
    ]);
  });

  it('shows a load failure for the shifts', async () => {
    setup({
      failures: { 'ShiftGeneration.listCalendar': 'PW_Error_Not_Found' },
    });
    expect(
      await screen.findByText(en['dayOfRoster.shift.loadFailed'])
    ).toBeInTheDocument();
  });

  it('switches shifts from the shift list', async () => {
    const user = userEvent.setup();
    const second = shift({
      shiftId: TOMORROW_ID,
      roleName: 'Pack Boxes',
      startsAt: at(13),
      endsAt: at(15),
    });
    const { transport } = setup({ shifts: [second, shift()] });
    await screen.findByRole('rowheader', { name: 'Ana Ruiz' });
    expect(calls(transport, 'Assignment.listShiftRoster')[0]?.input).toEqual({
      shiftId: SHIFT_ID,
    });
    await user.selectOptions(
      screen.getByLabelText(en['dayOfRoster.shift.label'], { exact: false }),
      TOMORROW_ID
    );
    await waitFor(() =>
      expect(
        calls(transport, 'Assignment.listShiftRoster').at(-1)?.input
      ).toEqual({
        shiftId: TOMORROW_ID,
      })
    );
  });

  it('has no axe violations on the roster', async () => {
    const { view } = setup();
    await screen.findByRole('rowheader', { name: 'Ana Ruiz' });
    await expectNoAxeViolations(view.container);
  });

  it('close-out passes the blue-button test from a saved draft', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup({
          adapters: withDraft(),
          route: '/today?draft=d1',
          roster: [
            person(1, 'Ana Ruiz', 'Checked In'),
            person(2, 'Ben Okafor'),
          ],
        }).transport;
      },
    });
    expect(visited).toEqual(['came', 'note', 'review']);
    expect(calls(transport, 'Hours.closeOutShift')[0]?.input).toEqual({
      request: {
        shiftId: SHIFT_ID,
        attendedAssignmentIds: [person(1, 'Ana Ruiz').assignmentId],
        noShowAssignmentIds: [person(2, 'Ben Okafor').assignmentId],
        leftEarly: [],
        thankYouNote: null,
      },
    });
  });

  it('close-out works with the keyboard only, with someone who came late and a note', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const ben = person(2, 'Ben Okafor');
    await expectKeyboardOnlyReachesPublish({
      render: () => {
        transport = setup({
          adapters: withDraft(),
          route: '/today?draft=d1',
          roster: [person(1, 'Ana Ruiz', 'Checked In'), ben],
        }).transport;
      },
      answers: {
        came: { [`came_${ben.assignmentId}`]: true },
        note: { note: 'Thank you all!' },
      },
    });
    expect(calls(transport, 'Hours.closeOutShift')[0]?.input).toMatchObject({
      request: {
        attendedAssignmentIds: [
          person(1, 'Ana Ruiz').assignmentId,
          ben.assignmentId,
        ],
        noShowAssignmentIds: [],
        thankYouNote: 'Thank you all!',
      },
    });
  });
});
