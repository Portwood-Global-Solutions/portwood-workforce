import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  PwApiError,
  type PersonSummary,
  type PlacementView,
  type ProgramView,
  type RoleSummary,
  type StaffUserView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en, keyByCustomLabel } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createMockWizardAdapters } from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { endsSoon, PlacementsScreen } from './PlacementsScreen';
import { PlacementWizardScreen } from './PlacementWizardScreen';
import {
  placementPublishError,
  roleChoices,
  toPlacementDraft,
} from './placementWizard';

const AVA = '003PW0000000000001';
const BEN = '003PW0000000000002';
const MENTOR = 'a0RPW0000000000001';
const DRIVER = 'a0RPW0000000000002';
const MORGAN = '005PW0000000000002';
const PLACEMENT_ID = 'a0SPW0000000000001';
const TODAY = new Date(2027, 2, 6);
const STEPS = [
  'find',
  'person',
  'role',
  'supervisor',
  'schedule',
  'term',
  'review',
];

type Transport = ReturnType<typeof createMockTransport>;
type User = ReturnType<typeof userEvent.setup>;

const errorText = (label: string) => {
  const key = keyByCustomLabel[label];
  if (!key) throw new Error(`No message for ${label}`);
  return en[key];
};

function placement(overrides: Partial<PlacementView> = {}): PlacementView {
  return sample('PlacementView', {
    placementId: PLACEMENT_ID,
    contactId: AVA,
    contactName: 'Ava Reed',
    roleName: 'Mentor',
    supervisorName: 'Morgan Supervisor',
    scheduleText: 'Tuesdays 4 to 6 pm',
    startDate: '2027-01-04',
    endDate: '2027-07-04',
    status: 'Active',
    endReason: null,
    hoursThisTerm: 12.5,
    ...overrides,
  }) as PlacementView;
}

function role(roleId: string, name: string): RoleSummary {
  return sample('RoleSummary', { roleId, name }) as RoleSummary;
}

const PROGRAMS: ProgramView[] = [
  sample('ProgramView', {
    programId: 'a0QPW0000000000001',
    name: 'Youth Mentoring',
    status: 'Active',
    roles: [role(MENTOR, 'Mentor')],
  }) as ProgramView,
  sample('ProgramView', {
    programId: 'a0QPW0000000000002',
    name: 'Meals on Wheels',
    status: 'Active',
    roles: [role(DRIVER, 'Weekly Driver')],
  }) as ProgramView,
  sample('ProgramView', {
    programId: 'a0QPW0000000000003',
    name: 'Old Program',
    status: 'Closed',
    roles: [role('a0RPW0000000000003', 'Old Role')],
  }) as ProgramView,
];

const STAFF: StaffUserView[] = [
  {
    userId: MORGAN,
    name: 'Morgan Supervisor',
    email: 'morgan@example.org',
    groups: ['PW_Coordinator'],
  },
];

const PEOPLE: PersonSummary[] = [
  sample('PersonSummary', {
    contactId: AVA,
    name: 'Ava Reed',
    email: 'ava@example.org',
    chapterName: null,
  }) as PersonSummary,
  sample('PersonSummary', {
    contactId: BEN,
    name: 'Ben Ortiz',
    email: 'ben@example.org',
    chapterName: 'North Chapter',
  }) as PersonSummary,
];

function transportWith(options: MockTransportOptions = {}) {
  return createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => PROGRAMS,
      'Setup.listStaffUsers': () => STAFF,
      'People.listPeople': () => ({
        people: PEOPLE,
        pageNumber: 1,
        hasMore: false,
      }),
      'Placements.savePlacement': () => placement(),
      'Placements.listPlacements': () => [placement()],
      'Placements.endPlacement': ({ placementId, endDate }) =>
        placement({ placementId, endDate, status: 'Ended' }),
      ...options.handlers,
    },
  });
}

function setupWizard(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  const view = renderWithProviders(
    <PlacementWizardScreen
      client={createConsoleClient(transport)}
      today={() => TODAY}
    />,
    { route: '/placements/new', wizardAdapters: createMockWizardAdapters() }
  );
  return { transport, view };
}

function setupList(options: MockTransportOptions = {}) {
  const transport = transportWith(options);
  const view = renderWithProviders(
    <PlacementsScreen
      client={createConsoleClient(transport)}
      today={() => TODAY}
    />,
    { route: '/placements' }
  );
  return { transport, view };
}

const calls = (transport: Transport, key: string) =>
  transport.calls.filter(call => call.key === key);

const shownStep = () =>
  document
    .querySelector('[data-pw-wizard-step]')
    ?.getAttribute('data-pw-wizard-step') ?? '';

async function onStep(stepId: string) {
  await waitFor(() => expect(shownStep()).toBe(stepId));
}

async function next(user: User) {
  const at = STEPS.indexOf(shownStep());
  await user.click(screen.getByRole('button', { name: /^Next$/ }));
  await onStep(STEPS[at + 1] ?? '');
}

/** Places Ava Reed as a Mentor under Morgan, for six months. */
async function placeAva(user: User) {
  await user.type(await screen.findByLabelText(/Name or email/), 'Ava');
  await next(user);
  await user.click(await screen.findByLabelText(/Ava Reed/));
  await next(user);
  await user.selectOptions(screen.getByLabelText(/^Role/), MENTOR);
  await next(user);
  await user.selectOptions(screen.getByLabelText(/^Supervisor/), MORGAN);
  await next(user);
  await user.type(screen.getByLabelText(/^Schedule/), 'Tuesdays 4 to 6 pm');
  await user.type(screen.getByLabelText(/Hours each week/), '2');
  await next(user);
  await user.type(screen.getByLabelText(/Last day/), '2027-09-06');
  await next(user);
}

describe('New placement wizard (PLC-002)', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <PlacementWizardScreen
        client={createConsoleClient(createMockTransport())}
      />,
      { route: '/placements/new', wizardAdapters: createMockWizardAdapters() }
    );
    expect(
      await screen.findByText(en['placements.find.question'])
    ).toBeInTheDocument();
  });

  it('passes the blue-button test and saves through Placements.savePlacement', async () => {
    let transport!: Transport;
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setupWizard().transport;
      },
      answers: {
        find: { personSearch: 'Ava' },
        person: { contactId: AVA },
        role: { roleId: MENTOR },
        schedule: { scheduleText: 'Tuesdays 4 to 6 pm' },
      },
    });
    expect(visited).toEqual(STEPS);
    expect(calls(transport, 'Placements.savePlacement')[0]?.input).toEqual({
      draft: {
        placementId: null,
        contactId: AVA,
        roleId: MENTOR,
        supervisorUserId: null,
        scheduleText: 'Tuesdays 4 to 6 pm',
        startDate: '2027-03-06',
        endDate: null,
        hoursPerWeek: null,
      },
    });
    expect(
      screen.getByText('Ava Reed is placed as a Mentor.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See all placements/ })
    ).toHaveAttribute('href', '/placements');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setupWizard(),
      answers: {
        find: { personSearch: 'Ava' },
        person: { contactId: AVA },
        role: { roleId: MENTOR },
        schedule: { scheduleText: 'Tuesdays 4 to 6 pm' },
      },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('places a mentor for six months: People.listPeople finds them and savePlacement shows its answer', async () => {
    const user = userEvent.setup();
    const { transport, view } = setupWizard();
    await placeAva(user);
    expect(screen.getByText('Ava Reed will be a Mentor.')).toBeInTheDocument();
    expect(
      screen.getByText('Morgan Supervisor supervises them.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('It runs March 6, 2027 to September 6, 2027.')
    ).toBeInTheDocument();
    expect(screen.getByText('About 2 hours each week.')).toBeInTheDocument();
    await expectNoAxeViolations(view.container);
    await user.click(screen.getByRole('button', { name: /Publish/ }));
    expect(
      await screen.findByText('Ava Reed is placed as a Mentor.')
    ).toBeInTheDocument();
    expect(calls(transport, 'People.listPeople')[0]?.input).toEqual({
      query: { text: 'Ava', pageSize: 25 },
    });
    expect(calls(transport, 'Placements.savePlacement')[0]?.input).toEqual({
      draft: {
        placementId: null,
        contactId: AVA,
        roleId: MENTOR,
        supervisorUserId: MORGAN,
        scheduleText: 'Tuesdays 4 to 6 pm',
        startDate: '2027-03-06',
        endDate: '2027-09-06',
        hoursPerWeek: 2,
      },
    });
  });

  it('asks for 2 letters, says when no one matches, offers open programs only, and refuses an end before the start', async () => {
    const user = userEvent.setup();
    let found: PersonSummary[] = [];
    setupWizard({
      handlers: {
        'People.listPeople': () => ({
          people: found,
          pageNumber: 1,
          hasMore: false,
        }),
      },
    });
    await user.type(await screen.findByLabelText(/Name or email/), 'A');
    await user.click(screen.getByRole('button', { name: /^Next$/ }));
    expect(
      await screen.findByText(en['placements.find.tooShort'])
    ).toBeInTheDocument();
    await user.type(screen.getByLabelText(/Name or email/), 'v');
    await next(user);
    await user.click(screen.getByRole('button', { name: /^Next$/ }));
    expect(shownStep()).toBe('person');
    found = PEOPLE;
    await user.click(screen.getByRole('button', { name: /^Back$/ }));
    await onStep('find');
    await next(user);
    await user.click(await screen.findByLabelText(/Ava Reed/));
    await next(user);
    const roles = within(screen.getByLabelText(/^Role/)).getAllByRole('option');
    expect(roles.map(o => o.textContent)).not.toContain(
      'Old Program: Old Role'
    );
    expect(roles.map(o => o.textContent)).toContain('Youth Mentoring: Mentor');
    await user.selectOptions(screen.getByLabelText(/^Role/), MENTOR);
    await next(user);
    await next(user);
    await user.type(screen.getByLabelText(/^Schedule/), 'Weekly');
    await next(user);
    await user.type(screen.getByLabelText(/Last day/), '2027-01-01');
    await user.click(screen.getByRole('button', { name: /^Next$/ }));
    expect(
      await screen.findByText(en['placements.term.endBeforeStart'])
    ).toBeInTheDocument();
    expect(shownStep()).toBe('term');
  });

  it.each([
    ['PW_Error_Validation', 'term'],
    ['PW_Error_Plc_Overlap', 'term'],
  ])(
    'shows the %s message in plain words on the %s step when savePlacement fails with it',
    async (label, step) => {
      const user = userEvent.setup();
      setupWizard({ failures: { 'Placements.savePlacement': label } });
      await placeAva(user);
      await user.click(screen.getByRole('button', { name: /Publish/ }));
      await onStep(step);
      expect(await screen.findByText(errorText(label))).toBeInTheDocument();
    }
  );

  it('turns answers into a PlacementDraft, programs into roles, and errors into steps', () => {
    expect(
      toPlacementDraft({
        contactId: AVA,
        roleId: MENTOR,
        supervisorUserId: '',
        scheduleText: '  Fridays  ',
        startDate: '2027-03-06',
        endDate: '',
        hoursPerWeek: '1.5',
      })
    ).toEqual({
      placementId: null,
      contactId: AVA,
      roleId: MENTOR,
      supervisorUserId: null,
      scheduleText: 'Fridays',
      startDate: '2027-03-06',
      endDate: null,
      hoursPerWeek: 1.5,
    });
    expect(roleChoices(PROGRAMS).map(r => r.roleId)).toEqual([MENTOR, DRIVER]);
    expect(
      placementPublishError(
        new PwApiError('PW_Error_Plc_Overlap', 'Placements.savePlacement')
      )
    ).toMatchObject({ stepId: 'term', field: 'startDate' });
    expect(placementPublishError(new Error('boom'))).toBeNull();
  });
});

describe('Placements list (PLC-002)', () => {
  it('calls Placements.listPlacements for current placements and shows its answer', async () => {
    const { transport, view } = setupList();
    const table = await screen.findByRole('table', { name: 'Placements (1)' });
    const row = within(table).getAllByRole('row')[1] as HTMLElement;
    expect(within(row).getByText('Ava Reed')).toBeInTheDocument();
    expect(within(row).getByText('Morgan Supervisor')).toBeInTheDocument();
    expect(
      within(row).getByText('January 4, 2027 to July 4, 2027')
    ).toBeInTheDocument();
    expect(within(row).getByText('12.5')).toBeInTheDocument();
    expect(calls(transport, 'Placements.listPlacements')[0]?.input).toEqual({
      filter: { statuses: ['Proposed', 'Active', 'Paused'], roleIds: [] },
    });
    await expectNoAxeViolations(view.container);
  });

  it('renders from the generated fixtures on the mock transport', async () => {
    renderWithProviders(
      <PlacementsScreen client={createConsoleClient(createMockTransport())} />,
      { route: '/placements' }
    );
    expect(await screen.findByText('Sample contact name')).toBeInTheDocument();
  });

  it('flags placements ending in the next 30 days, in words and with an icon', async () => {
    setupList({
      handlers: {
        'Placements.listPlacements': () => [
          placement({ endDate: '2027-03-26' }),
          placement({
            placementId: 'a0SPW0000000000002',
            contactId: BEN,
            contactName: 'Ben Ortiz',
            endDate: '2027-06-04',
          }),
        ],
      },
    });
    const table = await screen.findByRole('table', { name: 'Placements (2)' });
    const [, ava, ben] = within(table).getAllByRole('row') as HTMLElement[];
    const flag = within(ava as HTMLElement).getByText('Ends soon');
    expect(flag.closest('[data-tone="warning"]')).not.toBeNull();
    expect(within(ben as HTMLElement).queryByText('Ends soon')).toBeNull();
    expect(endsSoon(placement({ endDate: '2027-04-05' }), '2027-03-06')).toBe(
      true
    );
    expect(endsSoon(placement({ endDate: '2027-04-06' }), '2027-03-06')).toBe(
      false
    );
    expect(
      endsSoon(
        placement({ status: 'Paused', endDate: '2027-03-07' }),
        '2027-03-06'
      )
    ).toBe(false);
  });

  it('keeps 200 placements usable: paged, sorted, and reachable by keyboard', async () => {
    const user = userEvent.setup();
    const many = Array.from({ length: 200 }, (_, i) =>
      placement({
        placementId: `a0SPW${String(i).padStart(13, '0')}`,
        contactName: `Person ${String(200 - i).padStart(3, '0')}`,
      })
    );
    setupList({ handlers: { 'Placements.listPlacements': () => many } });
    expect(await screen.findByText('Person 001')).toBeInTheDocument();
    expect(screen.getAllByRole('row')).toHaveLength(26);
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: /^Next$/ }).focus();
    await user.keyboard('{Enter}');
    expect(await screen.findByText('Person 026')).toBeInTheDocument();
  });

  it('shows ended placements when asked, without an End button', async () => {
    const user = userEvent.setup();
    const { transport } = setupList({
      handlers: {
        'Placements.listPlacements': () => [
          placement({ status: 'Completed', endReason: 'Term Complete' }),
        ],
      },
    });
    await screen.findByText('Ava Reed');
    await user.selectOptions(screen.getByLabelText(/^Show/), 'done');
    await waitFor(() =>
      expect(calls(transport, 'Placements.listPlacements')).toHaveLength(2)
    );
    expect(calls(transport, 'Placements.listPlacements')[1]?.input).toEqual({
      filter: { statuses: ['Completed', 'Ended'], roleIds: [] },
    });
    expect(await screen.findByText('Completed')).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: /End the placement/ })
    ).toBeNull();
  });

  it('says what a placement is when there are none, with a button to add one', async () => {
    setupList({ handlers: { 'Placements.listPlacements': () => [] } });
    expect(
      await screen.findByText(en['placements.list.empty'])
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /Add a placement/ })
    ).toHaveAttribute('href', '/placements/new');
  });

  it('asks for a reason before ending, then calls Placements.endPlacement and shows its answer', async () => {
    const user = userEvent.setup();
    const { transport } = setupList();
    await user.click(
      await screen.findByRole('button', {
        name: 'End the placement for Ava Reed',
      })
    );
    const box = within(await screen.findByRole('dialog'));
    expect(box.getByLabelText(/Last day/)).toHaveValue('2027-03-06');
    await user.click(box.getByRole('button', { name: /End placement/ }));
    expect(
      await box.findByText(en['placements.end.needReason'])
    ).toBeInTheDocument();
    expect(calls(transport, 'Placements.endPlacement')).toHaveLength(0);
    await user.selectOptions(
      box.getByLabelText(/Why is it ending/),
      'Moved Away'
    );
    await user.click(box.getByRole('button', { name: /End placement/ }));
    expect(
      await screen.findByText("Ava Reed's placement has ended.")
    ).toBeInTheDocument();
    expect(calls(transport, 'Placements.endPlacement')[0]?.input).toEqual({
      placementId: PLACEMENT_ID,
      endDate: '2027-03-06',
      reason: 'Moved Away',
    });
    await waitFor(() =>
      expect(calls(transport, 'Placements.listPlacements')).toHaveLength(2)
    );
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('starts the last day on the first day when a placement has not started yet', async () => {
    const user = userEvent.setup();
    setupList({
      handlers: {
        'Placements.listPlacements': () => [
          placement({ status: 'Proposed', startDate: '2027-04-01' }),
        ],
      },
    });
    await user.click(
      await screen.findByRole('button', {
        name: 'End the placement for Ava Reed',
      })
    );
    const box = within(await screen.findByRole('dialog'));
    expect(box.getByLabelText(/Last day/)).toHaveValue('2027-04-01');
  });

  it.each(['PW_Error_Not_Found', 'PW_Error_Validation', 'PW_Error_Plc_Ended'])(
    'shows the %s message in plain words in the End box when endPlacement fails with it',
    async label => {
      const user = userEvent.setup();
      setupList({ failures: { 'Placements.endPlacement': label } });
      await user.click(
        await screen.findByRole('button', {
          name: 'End the placement for Ava Reed',
        })
      );
      const box = within(await screen.findByRole('dialog'));
      await user.selectOptions(box.getByLabelText(/Why is it ending/), 'Other');
      await user.click(box.getByRole('button', { name: /End placement/ }));
      expect(await box.findByText(errorText(label))).toBeInTheDocument();
    }
  );

  it('shows a refused list in plain words', async () => {
    setupList({
      failures: { 'Placements.listPlacements': 'PW_Error_Validation' },
    });
    expect(
      await screen.findByText(errorText('PW_Error_Validation'))
    ).toBeInTheDocument();
  });
});
