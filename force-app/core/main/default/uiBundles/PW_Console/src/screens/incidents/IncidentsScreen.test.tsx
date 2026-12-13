import { screen, waitFor, within } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type IncidentSeverity,
  type IncidentUpdate,
  type IncidentView,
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
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { IncidentsScreen } from './IncidentsScreen';
import {
  bySeverity,
  notesOf,
  PAGE_SIZE,
  severityKey,
  withSaved,
} from './incidents';
import { ReportIncidentScreen } from './ReportIncidentScreen';
import {
  NO_SHIFT,
  REPORT_WIZARD_ID,
  shiftAt,
  stepForError,
  toDraft,
} from './reportWizard';
import { routes } from './route';

const NOW = new Date(2027, 0, 15, 10, 30);
const SORT_ID = 'a0SPW0000000000001';
const PACK_ID = 'a0SPW0000000000002';
const incidentId = (n: number) => `a0PPW${String(n).padStart(13, '0')}`;

function incident(overrides: Partial<IncidentView> = {}): IncidentView {
  return sample('IncidentView', overrides) as IncidentView;
}

/** What a coordinator gets: no private details. */
function forCoordinator(overrides: Partial<IncidentView> = {}): IncidentView {
  return incident({
    whatHappened: null,
    whatWasDone: null,
    neededMedicalCare: null,
    followUpNotes: null,
    outcome: null,
    ...overrides,
  });
}

function shift(
  shiftId: string,
  roleName: string,
  startsAt: Date,
  endsAt: Date
): ShiftView {
  return sample('ShiftView', {
    shiftId,
    roleName,
    programName: 'Food Bank',
    startsAt: startsAt.toISOString(),
    endsAt: endsAt.toISOString(),
  }) as ShiftView;
}

const SHIFTS = [
  shift(
    SORT_ID,
    'Saturday Sort',
    new Date(2027, 0, 15, 8, 30),
    new Date(2027, 0, 15, 11, 30)
  ),
  shift(
    PACK_ID,
    'Afternoon Pack',
    new Date(2027, 0, 15, 13),
    new Date(2027, 0, 15, 15)
  ),
];

const INC_A = incident({
  incidentId: incidentId(1),
  name: 'INC-A',
  severity: 'High',
  status: 'Open',
  whatHappened: 'Cut on left hand',
  neededMedicalCare: true,
  followUpNotes: null,
  outcome: null,
  followUpDue: null,
});

/** The service adds each note above the earlier ones, with the date and author. */
function followedUp({ followUp }: { followUp: IncidentUpdate }): IncidentView {
  const earlier = current.followUpNotes;
  const note = followUp.followUpNote
    ? `2027-01-15 Sam Safety: ${followUp.followUpNote}`
    : null;
  current = {
    ...current,
    status: followUp.status,
    outcome: followUp.outcome ?? null,
    neededMedicalCare: followUp.neededMedicalCare ?? null,
    followUpNotes: [note, earlier].filter(Boolean).join('\n\n') || null,
  };
  return current;
}
let current = INC_A;

function setupList(rows: IncidentView[], options: MockTransportOptions = {}) {
  current = INC_A;
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Incidents.listIncidents': () => rows,
      'Incidents.updateIncident': followedUp,
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <IncidentsScreen client={createConsoleClient(transport)} />,
    { route: '/incidents' }
  );
  return { transport, view };
}

function setupReport(options: MockTransportOptions = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listCalendar': () => SHIFTS,
      'Incidents.reportIncident': ({ draft }) =>
        incident({
          name: 'INC-000042',
          kind: draft.kind,
          severity: draft.severity,
          status: 'Open',
        }),
      ...options.handlers,
    },
  });
  const view = renderWithProviders(
    <ReportIncidentScreen
      client={createConsoleClient(transport)}
      now={() => NOW}
    />,
    { route: '/incidents/new' }
  );
  return { transport, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

async function openIncident(user: UserEvent, name: string) {
  await user.click(
    await screen.findByRole('button', {
      name: en['incidents.list.open'].replace('{name}', name),
    })
  );
  return screen.getByRole('region', {
    name: en['incidents.detail.title'].replace('{name}', name),
  });
}

const stepShown = () =>
  document
    .querySelector('[data-pw-wizard-step]')
    ?.getAttribute('data-pw-wizard-step');

/** Gives the required answers and presses Next until the review step. */
async function driveToReview(user: UserEvent) {
  await waitFor(() => expect(stepShown()).toBe('kind'));
  while (stepShown() !== 'review') {
    const step = stepShown() ?? '';
    const given: Record<string, string> =
      (REQUIRED as Record<string, Record<string, string>>)[step] ?? {};
    for (const [name, value] of Object.entries(given)) {
      const radio = document.querySelector<HTMLInputElement>(
        `input[type="radio"][name="${name}"][value="${value}"]`
      );
      if (radio) await user.click(radio);
      else
        await user.type(
          document.querySelector(`[name="${name}"]`) as HTMLElement,
          value
        );
    }
    await user.click(screen.getByRole('button', { name: /^Next/ }));
    await waitFor(() => expect(stepShown()).not.toBe(step));
  }
}

const REQUIRED = {
  kind: { kind: 'Injury' },
  severity: { severity: 'High' },
  hurt: { anyoneHurt: 'Yes' },
  what: { description: 'A volunteer cut a hand on a box cutter.' },
};

describe('Incidents list (INC-003)', () => {
  it('renders the fixtures through listIncidents', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <IncidentsScreen client={createConsoleClient(transport)} />,
      { route: '/incidents' }
    );
    expect(await screen.findByText('Sample name')).toBeInTheDocument();
    expect(transport.calls[0]).toEqual({
      key: 'Incidents.listIncidents',
      input: { filter: { statuses: [], severities: [], range: null } },
    });
    expect(
      screen.getByRole('link', { name: /Report an incident/ })
    ).toHaveAttribute('href', '/incidents/new');
  });

  it('asks listIncidents for the picked status and severity', async () => {
    const user = userEvent.setup();
    const { transport } = setupList([INC_A]);
    await screen.findByText('INC-A');
    await user.selectOptions(
      screen.getByLabelText(
        new RegExp(`^${en['incidents.list.filterStatus']}`)
      ),
      'Investigating'
    );
    await user.selectOptions(
      screen.getByLabelText(
        new RegExp(`^${en['incidents.list.filterSeverity']}`)
      ),
      'Critical'
    );
    await user.click(screen.getByRole('button', { name: /^Show/ }));
    await waitFor(() =>
      expect(callsTo(transport, 'Incidents.listIncidents')).toHaveLength(2)
    );
    expect(callsTo(transport, 'Incidents.listIncidents')[1]?.input).toEqual({
      filter: {
        statuses: ['Investigating'],
        severities: ['Critical'],
        range: null,
      },
    });
  });

  it('pages 200 incidents 25 at a time, Critical first, every row reachable', async () => {
    const levels: IncidentSeverity[] = ['Low', 'Medium', 'High', 'Critical'];
    const rows = Array.from({ length: 200 }, (_, n) =>
      forCoordinator({
        incidentId: incidentId(n + 1),
        name: `INC-${String(n + 1).padStart(6, '0')}`,
        severity: levels[n % 4],
        occurredAt: new Date(2027, 0, 1 + (n % 14)).toISOString(),
      })
    );
    const user = userEvent.setup();
    setupList(rows);
    const table = await screen.findByRole('table');
    await within(table).findAllByRole('row');
    const opens = within(table).getAllByRole('button');
    expect(opens).toHaveLength(PAGE_SIZE);
    const firstRow = within(table).getAllByRole('row')[1] as HTMLElement;
    expect(firstRow).toHaveTextContent(en[severityKey('Critical')]);
    for (const open of opens) {
      open.focus();
      expect(open).toHaveFocus();
    }
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /Next page/ }));
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    const lastPage = bySeverity(rows).slice(-PAGE_SIZE);
    expect(lastPage.every(row => row.severity === 'Low')).toBe(true);
  });

  it('shows the plain words when the list cannot load', async () => {
    setupList([], {
      failures: { 'Incidents.listIncidents': 'PW_Error_Validation' },
    });
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });
});

describe('One incident (INC-003)', () => {
  it('hides the private details from a coordinator', async () => {
    const user = userEvent.setup();
    const { view } = setupList([forCoordinator({ name: 'INC-A' })]);
    const detail = await openIncident(user, 'INC-A');
    expect(
      within(detail).getByText(en['incidents.detail.privateHidden'])
    ).toBeVisible();
    expect(within(detail).queryByText('Cut on left hand')).toBeNull();
    expect(within(detail).queryByRole('button', { name: /Save/ })).toBeNull();
    expect(within(detail).getByRole('heading', { level: 2 })).toHaveFocus();
    await expectNoAxeViolations(view.container);
  });

  it('lets the safety officer add notes that keep their history, then close', async () => {
    const user = userEvent.setup();
    const { transport, view } = setupList([INC_A]);
    const detail = await openIncident(user, 'INC-A');
    expect(within(detail).getByText('Cut on left hand')).toBeVisible();
    expect(within(detail).getByText(en['incidents.detail.yes'])).toBeVisible();
    await expectNoAxeViolations(view.container);

    await user.type(
      within(detail).getByLabelText(/^Add a note/),
      'Called the volunteer.'
    );
    await user.selectOptions(
      within(detail).getByLabelText(/^Status/),
      'Investigating'
    );
    await user.click(within(detail).getByRole('button', { name: /^Save/ }));
    expect(
      await screen.findByText('Incident INC-A is saved.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Incidents.updateIncident')[0]?.input).toEqual({
      followUp: {
        incidentId: incidentId(1),
        status: 'Investigating',
        followUpNote: 'Called the volunteer.',
        followUpDue: null,
        outcome: null,
        neededMedicalCare: true,
      },
    });

    const again = screen.getByRole('region', { name: 'Incident INC-A' });
    await user.type(
      within(again).getByLabelText(/^Add a note/),
      'Volunteer is back at work.'
    );
    await user.selectOptions(within(again).getByLabelText(/^Status/), 'Closed');
    await user.click(within(again).getByRole('button', { name: /^Save/ }));
    expect(
      await within(again).findByText(en['incidents.followUp.outcomeRequired'])
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Incidents.updateIncident')).toHaveLength(1);

    await user.selectOptions(
      within(again).getByLabelText(/^Outcome/),
      'Resolved'
    );
    await user.click(within(again).getByRole('button', { name: /^Save/ }));
    await waitFor(() =>
      expect(callsTo(transport, 'Incidents.updateIncident')).toHaveLength(2)
    );
    const notes = within(
      screen.getByRole('region', { name: 'Incident INC-A' })
    ).getAllByRole('listitem');
    expect(notes.map(note => note.textContent)).toEqual([
      '2027-01-15 Sam Safety: Volunteer is back at work.',
      '2027-01-15 Sam Safety: Called the volunteer.',
    ]);
    const table = screen.getByRole('table');
    expect(
      within(table).getByText(en['incidents.status.closed'])
    ).toBeInTheDocument();
  });

  it('shows the plain words when the incident is gone', async () => {
    const user = userEvent.setup();
    setupList([INC_A], {
      failures: { 'Incidents.updateIncident': 'PW_Error_Not_Found' },
    });
    const detail = await openIncident(user, 'INC-A');
    await user.click(within(detail).getByRole('button', { name: /^Save/ }));
    expect(await within(detail).findByRole('alert')).toHaveTextContent(
      en['shared.error.notFound']
    );
  });
});

describe('Report an incident (INC-003)', () => {
  it('passes the blue-button test and reports on the shift going on now', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupReport().transport;
      },
      answers: REQUIRED,
    });
    expect(visited).toEqual([
      'kind',
      'severity',
      'hurt',
      'when',
      'where',
      'what',
      'done',
      'review',
    ]);
    expect(callsTo(transport, 'Incidents.reportIncident')[0]?.input).toEqual({
      draft: {
        shiftId: SORT_ID,
        eventId: null,
        occurredAt: NOW.toISOString(),
        kind: 'Injury',
        severity: 'High',
        anyoneHurt: 'Yes',
        description: 'A volunteer cut a hand on a box cutter.',
        involvedContactId: null,
        whatWasDone: null,
      },
    });
    expect(
      callsTo(transport, 'ShiftGeneration.listCalendar')[0]?.input
    ).toEqual({
      query: {
        range: { startDate: '2027-01-15', endDate: '2027-01-15' },
        programIds: [],
        locationIds: [],
      },
    });
    expect(
      screen.getByText(
        'Incident INC-000042 is reported. The safety contacts are told.'
      )
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /See incidents/ })).toHaveAttribute(
      'href',
      '/incidents'
    );
  });

  it('has no axe violations on the first step', async () => {
    const { view } = setupReport();
    await waitFor(() => expect(stepShown()).toBe('kind'));
    await expectNoAxeViolations(view.container);
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setupReport(),
      answers: REQUIRED,
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('shows the plain-words error on the step and keeps the answers', async () => {
    const user = userEvent.setup();
    setupReport({
      failures: { 'Incidents.reportIncident': 'PW_Error_Validation' },
    });
    await driveToReview(user);
    await user.click(screen.getByRole('button', { name: /^Publish/ }));
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    await waitFor(() => expect(stepShown()).toBe('what'));
    expect(screen.getByRole('textbox', { name: /What happened/ })).toHaveValue(
      REQUIRED.what.description
    );
  });

  it('opens the Where step when the shift is gone', async () => {
    const user = userEvent.setup();
    const { transport } = setupReport({
      failures: { 'Incidents.reportIncident': 'PW_Error_Not_Found' },
    });
    await driveToReview(user);
    await user.click(screen.getByRole('button', { name: /^Publish/ }));
    expect(
      await screen.findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    await waitFor(() => expect(stepShown()).toBe('where'));
    expect(screen.getByRole('combobox', { name: /Shift/ })).toHaveValue(
      SORT_ID
    );
    expect(callsTo(transport, 'Incidents.reportIncident')).toHaveLength(1);
  });
});

describe('the incidents helpers', () => {
  it('sorts most serious first, then newest', () => {
    const rows = [
      forCoordinator({
        incidentId: incidentId(1),
        name: 'A',
        severity: 'Low',
        occurredAt: '2027-01-02T00:00:00.000Z',
      }),
      forCoordinator({
        incidentId: incidentId(2),
        name: 'B',
        severity: 'Critical',
        occurredAt: '2027-01-01T00:00:00.000Z',
      }),
      forCoordinator({
        incidentId: incidentId(3),
        name: 'C',
        severity: 'Critical',
        occurredAt: '2027-01-03T00:00:00.000Z',
      }),
    ];
    expect(bySeverity(rows).map(row => row.name)).toEqual(['C', 'B', 'A']);
    const saved = { ...rows[0], severity: 'High' } as IncidentView;
    expect(withSaved(rows, saved).map(row => row.name)).toEqual([
      'C',
      'B',
      'A',
    ]);
  });

  it('reads the notes newest first', () => {
    expect(notesOf('b\n\na')).toEqual(['b', 'a']);
    expect(notesOf(null)).toEqual([]);
  });

  it('turns the answers into the report and finds the shift going on', () => {
    expect(shiftAt(SHIFTS, NOW.toISOString())?.shiftId).toBe(SORT_ID);
    expect(shiftAt(SHIFTS, new Date(2027, 0, 15, 12).toISOString())).toBeNull();
    expect(
      toDraft(
        {
          kind: 'Other',
          severity: 'Low',
          anyoneHurt: 'No',
          shiftId: NO_SHIFT,
          description: ' x ',
          whatWasDone: ' first aid ',
        },
        NOW
      )
    ).toMatchObject({
      shiftId: null,
      description: 'x',
      whatWasDone: 'first aid',
      occurredAt: NOW.toISOString(),
    });
    expect(stepForError(new Error('x'))).toBe('what');
  });

  it('adds Incidents and Report an incident to the menu with the wizard id', () => {
    expect(routes.map(route => route.path)).toEqual([
      'incidents',
      'incidents/new',
    ]);
    expect(routes[1]?.wizardIds).toEqual([REPORT_WIZARD_ID]);
  });
});
