import { screen, waitFor, within } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import {
  createConsoleClient,
  type EventView,
  type ProgramView,
  type SlotStatus,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { en } from '@/i18n/generated/catalog';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  type WizardAdapters,
} from '@/wizard';
import {
  expectBlueButtonReachesPublish,
  expectKeyboardOnlyReachesPublish,
} from '@/wizard/testing';
import { EventWizardScreen } from './EventWizardScreen';
import { EventsScreen, EVENTS_PAGE_SIZE, isoDay } from './EventsScreen';
import {
  activePrograms,
  EVENT_WIZARD_ID,
  sessionNames,
  toEventDraft,
  toIsoDateTime,
} from './eventWizard';
import { routes } from './route';

const MEALS_ID = 'a0PPW0000000000001';
const RESCUE_ID = 'a0PPW0000000000002';
const GARDEN_ID = 'a0PPW0000000000003';
const EVENT_ID = 'a0EPW0000000000001';
const PUBLIC_URL = 'https://example.test/portal/#/events/' + EVENT_ID;

/** 14 days from today, the way the acceptance scenario sets the date. */
function inTwoWeeks(): string {
  const day = new Date();
  day.setDate(day.getDate() + 14);
  return isoDay(day);
}

function program(overrides: Partial<ProgramView> = {}): ProgramView {
  return sample('ProgramView', overrides) as ProgramView;
}

function eventView(overrides: Partial<EventView> = {}): EventView {
  return sample('EventView', overrides) as EventView;
}

function slot(overrides: Partial<SlotStatus> = {}): SlotStatus {
  return sample('SlotStatus', overrides) as SlotStatus;
}

const PROGRAMS = [
  program({ programId: MEALS_ID, name: 'Community Meals', status: 'Active' }),
  program({ programId: RESCUE_ID, name: 'Food Rescue', status: 'Draft' }),
];

function setup(
  options: MockTransportOptions = {},
  wizardAdapters: WizardAdapters = createMockWizardAdapters(),
  route = '/events/new'
) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'ShiftGeneration.listPrograms': () => PROGRAMS,
      'ProviderSlots.getSlotStatuses': () => [
        slot({ slot: 'Payment', ready: true }),
      ],
      'EventRegistration.saveEventDraft': ({ draft }) =>
        eventView({
          eventId: draft.eventId ?? EVENT_ID,
          name: draft.name,
          status: 'Draft',
          publicUrl: null,
        }),
      'EventRegistration.publishEvent': ({ eventId }) =>
        eventView({
          eventId,
          name: 'Book Swap',
          status: 'Published',
          registered: 0,
          publicUrl: PUBLIC_URL,
        }),
      ...options.handlers,
    },
  });
  const client = createConsoleClient(transport);
  const view = renderWithProviders(<EventWizardScreen client={client} />, {
    wizardAdapters,
    route,
  });
  return { transport, view };
}

const calls = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const stepShown = () =>
  document
    .querySelector('[data-pw-wizard-step]')
    ?.getAttribute('data-pw-wizard-step');

async function next(user: UserEvent) {
  await user.click(await screen.findByRole('button', { name: /Next/ }));
}

/** A control by its label; optional fields add a word after it. */
async function control(label: string) {
  const escaped = label.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return screen.findByLabelText(new RegExp(`^${escaped}`));
}

async function retype(user: UserEvent, label: string, value: string) {
  const field = await control(label);
  await user.clear(field);
  await user.type(field, value);
}

/** From the start to the given step, with the scenario's answers. */
async function goTo(user: UserEvent, stepId: string) {
  const order = ['program', 'name', 'when', 'who', 'sessions', 'tickets'];
  await waitFor(() => expect(stepShown()).toBe('program'));
  for (const step of order) {
    if (step === stepId) return;
    if (step === 'name')
      await retype(user, en['events.wizard.about.field'], 'Book Swap');
    if (step === 'when')
      await retype(user, en['events.wizard.when.date'], inTwoWeeks());
    await next(user);
    await waitFor(() => expect(stepShown()).not.toBe(step));
  }
}

describe('New event wizard (EVT-004)', () => {
  it('passes the blue-button test and publishes through saveEventDraft and publishEvent', async () => {
    let transport!: ReturnType<typeof createMockTransport>;
    const date = inTwoWeeks();
    const { visited } = await expectBlueButtonReachesPublish({
      render: () => {
        transport = setup().transport;
      },
      answers: { name: { name: 'Book Swap' }, when: { date } },
    });
    expect(visited).toEqual([
      'program',
      'name',
      'when',
      'who',
      'sessions',
      'tickets',
      'review',
    ]);
    const [save] = calls(transport, 'EventRegistration.saveEventDraft');
    expect(save?.input).toEqual({
      draft: {
        programId: MEALS_ID,
        name: 'Book Swap',
        eventType: 'Attendee',
        startsAt: toIsoDateTime(date, '10:00'),
        endsAt: toIsoDateTime(date, '12:00'),
        capacity: null,
        sessions: [],
        ticketTypes: [
          { name: 'General', price: 0, capacity: null, requiresWaiver: false },
        ],
      },
    });
    expect(
      calls(transport, 'EventRegistration.publishEvent')[0]?.input
    ).toEqual({ eventId: EVENT_ID });
    expect(
      screen.getByText('Book Swap is published. People can sign up now.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: /Open the sign-up page/ })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See your events/ })
    ).toHaveAttribute('href', '/events');
  });

  it('passes the keyboard-only test', async () => {
    const { visited } = await expectKeyboardOnlyReachesPublish({
      render: () => setup(),
      answers: { name: { name: 'Book Swap' }, when: { date: inTwoWeeks() } },
    });
    expect(visited.at(-1)).toBe('review');
  });

  it('offers only the active programs from listPrograms', async () => {
    const { transport } = setup({
      handlers: {
        'ShiftGeneration.listPrograms': () => [
          ...PROGRAMS,
          program({
            programId: GARDEN_ID,
            name: 'Garden Days',
            status: 'Active',
          }),
        ],
      },
    });
    expect(
      await screen.findByRole('radio', { name: /Community Meals/ })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('radio', { name: /Garden Days/ })
    ).not.toBeChecked();
    expect(screen.queryByRole('radio', { name: /Food Rescue/ })).toBeNull();
    expect(calls(transport, 'ShiftGeneration.listPrograms')).toHaveLength(1);
    await expectNoAxeViolations();
  });

  it('says to start a program first when none is active', async () => {
    const user = userEvent.setup();
    setup({
      handlers: { 'ShiftGeneration.listPrograms': () => [PROGRAMS[1]!] },
    });
    await waitFor(() => expect(stepShown()).toBe('program'));
    await next(user);
    expect(
      await screen.findByText(en['events.wizard.program.none'])
    ).toBeInTheDocument();
    expect(stepShown()).toBe('program');
  });

  it('reads the scenario answers back on the review step', async () => {
    const user = userEvent.setup();
    setup();
    await goTo(user, 'sessions');
    await user.type(
      await control(en['events.wizard.sessions.field']),
      'Swap Hour'
    );
    await next(user);
    await retype(user, en['events.wizard.tickets.spots'], '60');
    await next(user);
    expect(
      await screen.findByText('Community Meals runs it.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('The event is called Book Swap.')
    ).toBeInTheDocument();
    expect(screen.getByText('It is for: Guests.')).toBeInTheDocument();
    expect(screen.getByText('It has 1 part: Swap Hour.')).toBeInTheDocument();
    expect(
      screen.getByText('The ticket is General. It is free.')
    ).toBeInTheDocument();
    expect(screen.getByText('There are 60 spots.')).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('shows the end-before-start message on the When step and stays there', async () => {
    const user = userEvent.setup();
    const { transport } = setup();
    await goTo(user, 'when');
    await retype(user, en['events.wizard.when.date'], inTwoWeeks());
    await retype(user, en['events.wizard.when.start'], '12:00');
    await retype(user, en['events.wizard.when.end'], '10:00');
    await next(user);
    expect(
      await screen.findByText(en['shiftGeneration.error.endsBeforeStart'])
    ).toBeInTheDocument();
    expect(stepShown()).toBe('when');
    expect(calls(transport, 'EventRegistration.saveEventDraft')).toHaveLength(
      0
    );
  });

  it('stops a paid ticket on the Tickets step until the payment slot is ready, and a free one goes on', async () => {
    const user = userEvent.setup();
    const { transport } = setup({
      handlers: {
        'ProviderSlots.getSlotStatuses': () => [
          slot({ slot: 'Payment', ready: false }),
        ],
      },
    });
    await goTo(user, 'tickets');
    await retype(user, en['events.wizard.tickets.ticketName'], 'Supporter');
    await retype(user, en['events.wizard.tickets.price'], '25.00');
    await next(user);
    expect(
      await screen.findByText(en['providerSlots.error.slotNotReady'])
    ).toBeInTheDocument();
    expect(stepShown()).toBe('tickets');
    await retype(user, en['events.wizard.tickets.price'], '0');
    await next(user);
    await user.click(await screen.findByRole('button', { name: /Publish/ }));
    await screen.findByText('Book Swap is published. People can sign up now.');
    expect(calls(transport, 'EventRegistration.publishEvent')).toHaveLength(1);
  });

  it.each([
    ['PW_Error_Validation', 'shared.error.validation', 'name'],
    [
      'PW_Error_Shf_Ends_Before_Start',
      'shiftGeneration.error.endsBeforeStart',
      'when',
    ],
    ['PW_Error_Not_Found', 'shared.error.notFound', 'review'],
    ['PW_Error_Evt_No_Tickets', 'eventRegistration.error.noTickets', 'tickets'],
    [
      'PW_Error_Prv_Slot_Not_Ready',
      'providerSlots.error.slotNotReady',
      'tickets',
    ],
  ] as const)(
    'shows %s from publishEvent in plain words and goes to the right step',
    async (labelKey, messageKey, stepId) => {
      const user = userEvent.setup();
      setup({ failures: { 'EventRegistration.publishEvent': labelKey } });
      await goTo(user, 'review');
      await waitFor(() => expect(stepShown()).toBe('review'));
      await user.click(await screen.findByRole('button', { name: /Publish/ }));
      expect(await screen.findByText(en[messageKey])).toBeInTheDocument();
      await waitFor(() => expect(stepShown()).toBe(stepId));
    }
  );

  it('Stop on the name step keeps a wizard draft that reopens with the name filled in', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const { transport, view } = setup({}, adapters);
    await goTo(user, 'name');
    await retype(user, en['events.wizard.about.field'], 'Book Swap');
    expect(screen.getByRole('button', { name: /Back/ })).toHaveAttribute(
      'data-pw-action',
      'back'
    );
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(async () =>
      expect(await drafts.listDrafts(EVENT_WIZARD_ID)).toHaveLength(1)
    );
    // Too early to save an event: no time or ticket yet.
    expect(calls(transport, 'EventRegistration.saveEventDraft')).toHaveLength(
      0
    );
    const [saved] = await drafts.listDrafts(EVENT_WIZARD_ID);
    expect(saved).toMatchObject({ stepId: 'name', title: 'Book Swap' });
    view.unmount();

    setup({}, adapters, `/events/new?draft=${saved?.draftId ?? ''}`);
    expect(
      await screen.findByLabelText<HTMLInputElement>(
        en['events.wizard.about.field']
      )
    ).toHaveValue('Book Swap');
  });

  it('Stop on the Tickets step saves the event as a Draft, and Publish later uses the same event', async () => {
    const user = userEvent.setup();
    const drafts = createMemoryDraftAdapter();
    const adapters = createMockWizardAdapters({ drafts });
    const { transport, view } = setup({}, adapters);
    await goTo(user, 'tickets');
    await screen.findByLabelText(en['events.wizard.tickets.ticketName']);
    await user.click(screen.getByRole('button', { name: /Stop/ }));
    await waitFor(() =>
      expect(calls(transport, 'EventRegistration.saveEventDraft')).toHaveLength(
        1
      )
    );
    expect(calls(transport, 'EventRegistration.publishEvent')).toHaveLength(0);
    const [saved] = await drafts.listDrafts(EVENT_WIZARD_ID);
    expect(saved).toMatchObject({
      stepId: 'tickets',
      answers: { name: 'Book Swap', eventId: EVENT_ID },
    });
    view.unmount();

    const reopened = setup(
      {},
      adapters,
      `/events/new?draft=${saved?.draftId ?? ''}`
    );
    await screen.findByLabelText(en['events.wizard.tickets.ticketName']);
    await next(user);
    await user.click(await screen.findByRole('button', { name: /Publish/ }));
    await screen.findByText('Book Swap is published. People can sign up now.');
    expect(
      calls(reopened.transport, 'EventRegistration.saveEventDraft')[0]?.input
    ).toMatchObject({ draft: { eventId: EVENT_ID } });
  });

  it('says so when the programs cannot load', async () => {
    setup({
      failures: { 'ShiftGeneration.listPrograms': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByText(en['common.error.generic'])
    ).toBeInTheDocument();
  });
});

describe('the event wizard answers', () => {
  it('trims parts, drops blanks and repeats, and keeps the order', () => {
    expect(sessionNames(' Swap Hour \n\nTalk\r\nswap hour\n')).toEqual([
      'Swap Hour',
      'Talk',
    ]);
  });

  it('turns a paid ticket with spots into the service draft', () => {
    expect(
      toEventDraft({
        eventId: EVENT_ID,
        programId: MEALS_ID,
        name: ' Gala ',
        date: '2027-03-01',
        start: '18:00',
        end: '21:00',
        eventType: 'Both',
        sessions: 'Dinner',
        ticketName: 'Supporter',
        price: '25.50',
        spots: '60',
      })
    ).toMatchObject({
      eventId: EVENT_ID,
      name: 'Gala',
      eventType: 'Both',
      capacity: 60,
      sessions: [{ name: 'Dinner' }],
      ticketTypes: [{ name: 'Supporter', price: 25.5, capacity: 60 }],
    });
  });

  it('keeps programs that are running, by name', () => {
    expect(
      activePrograms([
        program({ name: 'b', status: 'Active' }),
        program({ name: 'A', status: 'Active' }),
        program({ name: 'C', status: 'Paused' }),
      ]).map(p => p.name)
    ).toEqual(['A', 'b']);
  });

  it('adds Events and New event to the Events menu with the wizard id', () => {
    expect(routes.map(r => r.path)).toEqual(['events', 'events/new']);
    expect(routes.every(r => r.menu?.section === 'events')).toBe(true);
    expect(routes[1]?.wizardIds).toEqual([EVENT_WIZARD_ID]);
  });
});

describe('Events list (EVT-004)', () => {
  const TODAY = new Date(2027, 0, 4, 9, 0);

  function renderList(rows: EventView[], options: MockTransportOptions = {}) {
    const transport = createMockTransport({
      ...options,
      handlers: { 'EventRegistration.listEvents': () => rows },
    });
    renderWithProviders(
      <EventsScreen client={createConsoleClient(transport)} today={TODAY} />,
      { route: '/events' }
    );
    return transport;
  }

  it('asks listEvents for the next 90 days', async () => {
    const transport = renderList([]);
    expect(
      await screen.findByText(en['events.list.empty'])
    ).toBeInTheDocument();
    expect(calls(transport, 'EventRegistration.listEvents')[0]?.input).toEqual({
      query: {
        range: { startDate: '2027-01-04', endDate: '2027-04-04' },
        programIds: [],
        statuses: [],
      },
    });
  });

  it('shows 200 events soonest first, a page at a time, sortable and reachable by keyboard', async () => {
    const user = userEvent.setup();
    const rows = Array.from({ length: 200 }, (_, i) => {
      const at = new Date(2027, 0, 5, 10 + (199 - i), 0);
      return eventView({
        eventId: `e${i}`,
        name: `Event ${String(200 - i).padStart(3, '0')}`,
        status: 'Published',
        startsAt: at.toISOString(),
        endsAt: new Date(at.getTime() + 2 * 3600000).toISOString(),
      });
    });
    renderList(rows);
    const table = await screen.findByRole('table');
    const bodyRows = () => within(table).getAllByRole('row').slice(1);
    await waitFor(() => expect(bodyRows()).toHaveLength(EVENTS_PAGE_SIZE));
    expect(bodyRows()[0]).toHaveTextContent('Event 001');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    const later = screen.getByRole('button', { name: /Next page/ });
    later.focus();
    for (let page = 2; page <= 8; page++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(bodyRows().at(-1)).toHaveTextContent('Event 200');
    expect(later).toBeDisabled();

    const sort = screen.getByRole('button', { name: /Latest first/ });
    sort.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 1 of 8')).toBeInTheDocument();
    expect(bodyRows()[0]).toHaveTextContent('Event 200');
    expect(
      screen.getByRole('button', { name: /Soonest first/ })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
  });

  it('shows the status in words, the count signed up, and the New event button', async () => {
    renderList([
      eventView({ name: 'Book Swap', status: 'Published', registered: 0 }),
    ]);
    const row = (await screen.findByText('Book Swap')).closest('tr');
    expect(row).not.toBeNull();
    expect(within(row!).getByText('Published')).toBeInTheDocument();
    expect(within(row!).getByText('0')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /New event/ })).toHaveAttribute(
      'href',
      '/events/new'
    );
  });

  it('says so when the list cannot load', async () => {
    renderList([], {
      failures: { 'EventRegistration.listEvents': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByText(en['common.table.error'])
    ).toBeInTheDocument();
  });
});
