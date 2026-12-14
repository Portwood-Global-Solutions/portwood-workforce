import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type EventView,
  type RegistrationRequest,
  type ScanResult,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en, es } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '@/test/axe';
import { fixture, ticketTypeFixtures } from '@/test/fixtures';
import { renderWithProviders } from '@/test/render';
import { EventDoorScreen } from './EventDoorScreen';
import {
  DOOR_PAGE_SIZE,
  DOOR_ROUTE,
  noTickets,
  scanMessage,
  type TicketChoice,
} from './eventDoor';
import { route } from './route';

const TODAY = new Date(2027, 0, 15, 8, 0);
const RUN_ID = 'a0FPW00000000012AA';
const ADULT = fixture(ticketTypeFixtures[0]!, { Name: 'Adult' });
const TICKETS: TicketChoice[] = [
  { ticketTypeId: ADULT.Id, name: ADULT.Name },
  {
    ticketTypeId: ticketTypeFixtures[1]!.Id,
    name: ticketTypeFixtures[1]!.Name,
  },
];

function eventView(overrides: Partial<EventView> = {}): EventView {
  return sample('EventView', {
    status: 'Published',
    startsAt: new Date(2027, 0, 15, 9, 0).toISOString(),
    endsAt: new Date(2027, 0, 15, 12, 0).toISOString(),
    ...overrides,
  }) as EventView;
}

const RUN = eventView({
  eventId: RUN_ID,
  name: 'Spring Fun Run',
  registered: 12,
  checkedIn: 5,
});

function scanAnswer(overrides: Partial<ScanResult>): ScanResult {
  return sample('ScanResult', overrides) as ScanResult;
}

function setup(
  options: MockTransportOptions = {},
  { route: at = `${DOOR_ROUTE}?event=${RUN_ID}`, tickets = TICKETS } = {}
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'EventRegistration.listEvents': () => [RUN],
      ...options.handlers,
    },
  });
  const user = userEvent.setup();
  renderWithProviders(
    <EventDoorScreen
      client={createConsoleClient(transport)}
      today={TODAY}
      loadTickets={() => Promise.resolve(tickets)}
    />,
    { route: at }
  );
  return { transport, user };
}

function calls(transport: ReturnType<typeof createMockTransport>, key: string) {
  return transport.calls.filter(call => call.key === key);
}

async function scan(user: ReturnType<typeof userEvent.setup>, code: string) {
  const box = await screen.findByLabelText(
    new RegExp(en['eventDoor.scan.label'])
  );
  await user.clear(box);
  if (code) await user.type(box, code);
  await user.click(
    screen.getByRole('button', { name: en['eventDoor.scan.go'] })
  );
}

function count(label: string): HTMLElement {
  return screen.getByText(label).closest('.pw-stat') as HTMLElement;
}

async function openWalkUp(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', { name: en['eventDoor.walkUp.open'] })
  );
  return screen.findByRole('dialog', { name: en['eventDoor.walkUp.title'] });
}

async function fillWalkUp(
  user: ReturnType<typeof userEvent.setup>,
  dialog: HTMLElement
) {
  const box = within(dialog);
  await user.type(
    box.getByLabelText(new RegExp(en['eventDoor.walkUp.firstName'])),
    'Maya'
  );
  await user.type(
    box.getByLabelText(new RegExp(en['eventDoor.walkUp.lastName'])),
    'Lopez'
  );
  await user.type(
    box.getByLabelText(new RegExp(en['eventDoor.walkUp.email'])),
    'maya.lopez@example.org'
  );
  await user.selectOptions(
    box.getByLabelText(new RegExp(en['eventDoor.walkUp.ticket'])),
    ADULT.Id
  );
}

describe('EventDoorScreen', () => {
  it('lists today’s published events from the mock transport', async () => {
    const transport = createMockTransport();
    renderWithProviders(
      <EventDoorScreen client={createConsoleClient(transport)} today={TODAY} />,
      { route: DOOR_ROUTE }
    );
    expect(await screen.findByText('Sample name')).toBeInTheDocument();
    expect(transport.calls[0]).toEqual({
      key: 'EventRegistration.listEvents',
      input: {
        query: {
          range: { startDate: '2027-01-15', endDate: '2027-01-15' },
          programIds: [],
          statuses: ['Published'],
        },
      },
    });
  });

  it('opens an event’s door from its row and goes back to the list', async () => {
    const { user } = setup({}, { route: DOOR_ROUTE });
    await user.click(
      await screen.findByRole('button', {
        name: en['eventDoor.events.openNamed'].replace(
          '{name}',
          'Spring Fun Run'
        ),
      })
    );
    expect(
      await screen.findByRole('region', { name: 'Spring Fun Run' })
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['eventDoor.change'] })
    );
    expect(
      await screen.findByRole('table', { name: en['eventDoor.events.caption'] })
    ).toBeInTheDocument();
  });

  it('says so when the link names an event that is not today', async () => {
    setup({}, { route: `${DOOR_ROUTE}?event=a0FPW00000000099AA` });
    expect(
      await screen.findByText(en['eventDoor.notFound'])
    ).toBeInTheDocument();
  });

  it('checks a scanned ticket in and adds the party to the count', async () => {
    const { transport, user } = setup({
      handlers: {
        'EventRegistration.scanTicket': () =>
          scanAnswer({
            outcome: 'Admitted',
            partyName: 'Ana Ruiz',
            partySize: 2,
          }),
      },
    });
    await scan(user, ' K7Q2M9XA ');
    expect(
      await screen.findByText('Ana Ruiz is checked in, a party of 2.')
    ).toBeInTheDocument();
    expect(calls(transport, 'EventRegistration.scanTicket')[0]?.input).toEqual({
      eventId: RUN_ID,
      ticketCode: 'K7Q2M9XA',
    });
    expect(count(en['eventDoor.count.checkedIn'])).toHaveTextContent('7');
    expect(
      screen.getByLabelText(new RegExp(en['eventDoor.scan.label']))
    ).toHaveValue('');
  });

  it('says a ticket scanned twice was already used, with an icon, and keeps the count', async () => {
    const { user } = setup({
      handlers: {
        'EventRegistration.scanTicket': () =>
          scanAnswer({
            outcome: 'AlreadyAdmitted',
            partyName: 'Ana Ruiz',
            partySize: 2,
          }),
      },
    });
    await scan(user, 'K7Q2M9XA');
    const words = await screen.findByText(
      'This ticket was already used. Ana Ruiz is already checked in.'
    );
    expect(words.closest('.pw-notice')).toHaveClass('pw-notice--warning');
    expect(words.closest('.pw-notice')?.querySelector('svg')).not.toBeNull();
    expect(count(en['eventDoor.count.checkedIn'])).toHaveTextContent('5');
  });

  it.each([
    ['WrongEvent', 'eventDoor.scan.wrongEvent'],
    ['Cancelled', 'eventDoor.scan.cancelled'],
    ['NotFound', 'eventDoor.scan.notFound'],
  ] as const)('explains a %s ticket in plain words', async (outcome, key) => {
    const { user } = setup({
      handlers: {
        'EventRegistration.scanTicket': () =>
          scanAnswer({ outcome, partyName: null, partySize: null }),
      },
    });
    await scan(user, 'ZZZZZZZZ');
    expect(await screen.findByText(en[key])).toBeInTheDocument();
    expect(count(en['eventDoor.count.checkedIn'])).toHaveTextContent('5');
  });

  it('shows the PW_Error_Validation message on the scan box when it is empty', async () => {
    const { transport, user } = setup();
    await scan(user, '');
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
    expect(calls(transport, 'EventRegistration.scanTicket')).toHaveLength(0);
  });

  it('shows the PW_Error_Validation message when the service refuses the code', async () => {
    const { user } = setup({
      failures: { 'EventRegistration.scanTicket': 'PW_Error_Validation' },
    });
    await scan(user, 'K7Q2M9XA');
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it('registers a walk-up at the door and adds one to the signed-up count', async () => {
    const { transport, user } = setup({
      handlers: {
        'EventRegistration.registerWalkUp': () =>
          sample('RegistrationResult', {
            status: 'Registered',
            paymentRequired: false,
          }),
      },
    });
    const dialog = await openWalkUp(user);
    await fillWalkUp(user, dialog);
    await user.click(
      within(dialog).getByRole('button', { name: en['eventDoor.walkUp.go'] })
    );
    expect(
      await screen.findByText('Maya Lopez is signed up.')
    ).toBeInTheDocument();
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    const request = calls(transport, 'EventRegistration.registerWalkUp')[0]
      ?.input as { request: RegistrationRequest };
    expect(request.request).toEqual({
      eventId: RUN_ID,
      attendees: [
        {
          firstName: 'Maya',
          lastName: 'Lopez',
          ticketTypeId: ADULT.Id,
          minor: false,
          sessionIds: [],
        },
      ],
      answers: [],
      email: 'maya.lopez@example.org',
      firstName: 'Maya',
      lastName: 'Lopez',
      joinWaitlist: false,
    });
    expect(count(en['eventDoor.count.registered'])).toHaveTextContent('13');
  });

  it('says when a walk-up lands on the waitlist and keeps the count', async () => {
    const { user } = setup({
      handlers: {
        'EventRegistration.registerWalkUp': () =>
          sample('RegistrationResult', { status: 'Waitlisted' }),
      },
    });
    const dialog = await openWalkUp(user);
    await fillWalkUp(user, dialog);
    await user.click(
      within(dialog).getByRole('button', { name: en['eventDoor.walkUp.go'] })
    );
    expect(
      await screen.findByText('Maya Lopez is on the waitlist.')
    ).toBeInTheDocument();
    expect(count(en['eventDoor.count.registered'])).toHaveTextContent('12');
  });

  it('shows the PW_Error_Evt_Sold_Out message in the Add walk-up box', async () => {
    const { user } = setup({
      failures: { 'EventRegistration.registerWalkUp': 'PW_Error_Evt_Sold_Out' },
    });
    const dialog = await openWalkUp(user);
    await fillWalkUp(user, dialog);
    await user.click(
      within(dialog).getByRole('button', { name: en['eventDoor.walkUp.go'] })
    );
    expect(
      await within(dialog).findByText(en['eventRegistration.error.soldOut'])
    ).toBeInTheDocument();
    expect(count(en['eventDoor.count.registered'])).toHaveTextContent('12');
  });

  it('asks for the name and ticket before it signs anyone up', async () => {
    const { transport, user } = setup();
    const dialog = await openWalkUp(user);
    await user.click(
      within(dialog).getByRole('button', { name: en['eventDoor.walkUp.go'] })
    );
    expect(
      within(dialog).getAllByText(en['eventDoor.walkUp.required'])
    ).toHaveLength(3);
    expect(calls(transport, 'EventRegistration.registerWalkUp')).toHaveLength(
      0
    );
  });

  it('picks the only ticket for you', async () => {
    const { user } = setup({}, { tickets: TICKETS.slice(0, 1) });
    const dialog = await openWalkUp(user);
    expect(
      within(dialog).getByLabelText(new RegExp(en['eventDoor.walkUp.ticket']))
    ).toHaveValue(ADULT.Id);
  });

  it('says walk-ups cannot be added when the event’s tickets are not known', async () => {
    const { user } = setup({}, { tickets: [] });
    const dialog = await openWalkUp(user);
    expect(
      within(dialog).getByText(en['eventDoor.walkUp.noTickets'])
    ).toBeInTheDocument();
    expect(
      within(dialog).queryByRole('button', { name: en['eventDoor.walkUp.go'] })
    ).not.toBeInTheDocument();
    await expect(noTickets(RUN_ID)).resolves.toEqual([]);
  });

  it('keeps 200 events usable: paged, sorted, and reachable by keyboard', async () => {
    const rows = Array.from({ length: 200 }, (_, i) =>
      eventView({
        eventId: `a0FPW${String(i).padStart(13, '0')}`,
        name: `Event ${String(i + 1).padStart(3, '0')}`,
        startsAt: new Date(2027, 0, 15, 6, i).toISOString(),
        endsAt: new Date(2027, 0, 15, 20, 0).toISOString(),
      })
    ).reverse();
    const { user } = setup(
      { handlers: { 'EventRegistration.listEvents': () => rows } },
      { route: DOOR_ROUTE }
    );
    const table = await screen.findByRole('table', {
      name: en['eventDoor.events.caption'],
    });
    const bodyRows = () => within(table).getAllByRole('row').slice(1);
    expect(bodyRows()).toHaveLength(DOOR_PAGE_SIZE);
    expect(bodyRows()[0]).toHaveTextContent('Event 001');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    screen.getByRole('button', { name: en['eventDoor.events.next'] }).focus();
    for (let page = 2; page <= 8; page++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(bodyRows().at(-1)).toHaveTextContent('Event 200');
    screen.getByRole('button', { name: en['eventDoor.events.latest'] }).focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    expect(bodyRows()[0]).toHaveTextContent('Event 200');
  });

  it('works by keyboard alone with no axe violations', async () => {
    const { transport, user } = setup(
      {
        handlers: {
          'EventRegistration.scanTicket': () =>
            scanAnswer({
              outcome: 'Admitted',
              partyName: 'Ana Ruiz',
              partySize: 1,
            }),
        },
      },
      { route: DOOR_ROUTE }
    );
    await screen.findByText('Spring Fun Run');
    await expectNoAxeViolations();
    const open = screen.getByRole('button', {
      name: en['eventDoor.events.openNamed'].replace(
        '{name}',
        'Spring Fun Run'
      ),
    });
    while (document.activeElement !== open) await user.tab();
    await user.keyboard('{Enter}');
    const box = await screen.findByLabelText(
      new RegExp(en['eventDoor.scan.label'])
    );
    while (document.activeElement !== box) await user.tab();
    await user.keyboard('K7Q2M9XA{Enter}');
    expect(
      await screen.findByText('Ana Ruiz is checked in.')
    ).toBeInTheDocument();
    expect(calls(transport, 'EventRegistration.scanTicket')).toHaveLength(1);
    const walkUp = screen.getByRole('button', {
      name: en['eventDoor.walkUp.open'],
    });
    while (document.activeElement !== walkUp) await user.tab();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    await waitFor(() =>
      expect(dialog).toContainElement(document.activeElement as HTMLElement)
    );
    await expectNoAxeViolations();
    await user.keyboard('{Escape}');
    await waitFor(() => expect(document.activeElement).toBe(walkUp));
  });

  it('has every word in English and Spanish', () => {
    const keys = Object.keys(en).filter(key => key.startsWith('eventDoor.'));
    expect(keys.length).toBeGreaterThan(30);
    for (const key of keys) expect(es[key as keyof typeof es]).toBeTruthy();
    expect(
      scanMessage(scanAnswer({ outcome: 'AlreadyAdmitted', partyName: null }), {
        t: key => en[key as keyof typeof en] ?? key,
        plural: () => '',
      }).text
    ).toBe(en['eventDoor.scan.alreadyAdmittedNoName']);
  });

  it('puts the Door in the Events menu at #/events/door', () => {
    expect(route.path).toBe(DOOR_ROUTE.slice(1));
    expect(route.menu).toMatchObject({
      section: 'events',
      labelKey: 'eventDoor.menu',
    });
  });
});
