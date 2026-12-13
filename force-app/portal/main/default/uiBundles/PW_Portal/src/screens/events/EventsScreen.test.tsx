import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  type PublicEventView,
  type RegistrationRequest,
  type TicketView,
} from '@/api/generated';
import { sample, type MockTransportOptions } from '@/api/mocks';
import { en, es } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import type { PortalPageRoute } from '../../portal/navigation';
import { EVENTS_PAGE_SIZE, eventPath, signUpRequest } from './portalEvents';
import { routes } from './route';

const RUN_ID = 'a0FPW00000000012AA';
const SWAP_ID = 'a0FPW00000000022AA';
const ADULT_ID = 'a5YPW00000000012AA';
const SIGN_IN = TEST_PAGES.find(page => page.path === 'sign-in')!;
const PAGES: PortalPageRoute[] = [...routes, SIGN_IN];

function inDays(days: number, hour: number): string {
  const day = new Date();
  day.setDate(day.getDate() + days);
  day.setHours(hour, 0, 0, 0);
  return day.toISOString();
}

function publicEvent(
  overrides: Partial<PublicEventView> = {}
): PublicEventView {
  return sample('PublicEventView', {
    eventId: RUN_ID,
    name: 'Spring Fun Run',
    descriptionHtml: 'A 5K <b>loop</b> around the lake.',
    startsAt: inDays(21, 9),
    endsAt: inDays(21, 12),
    locationName: 'Lakeside Park',
    virtualEvent: false,
    spotsLeft: 40,
    ticketTypes: [
      {
        ticketTypeId: ADULT_ID,
        name: 'Adult',
        price: 0,
        spotsLeft: 40,
        requiresWaiver: false,
        minimumAge: 18,
      },
    ],
    sessions: [],
    shareUrl: `https://example.test/#/events/${RUN_ID}`,
    ...overrides,
  }) as PublicEventView;
}

const RUN = publicEvent();
const SWAP = publicEvent({
  eventId: SWAP_ID,
  name: 'Book Swap',
  startsAt: inDays(14, 10),
  endsAt: inDays(14, 12),
  locationName: 'Main Library',
  spotsLeft: 30,
  ticketTypes: [
    {
      ticketTypeId: 'a5YPW00000000022AA',
      name: 'General',
      price: 0,
      spotsLeft: 30,
      requiresWaiver: false,
      minimumAge: null,
    },
  ],
});

function ticket(overrides: Partial<TicketView> = {}): TicketView {
  return sample('TicketView', {
    registrationId: 'a0RPW00000000012AA',
    eventName: 'Spring Fun Run',
    startsAt: RUN.startsAt,
    locationName: 'Lakeside Park',
    ticketCode: 'K7Q2M9XA',
    partySize: 1,
    status: 'Registered',
    attendeeNames: ['Ava Reed'],
    ...overrides,
  }) as TicketView;
}

function open(
  at: string,
  options: MockTransportOptions & { signedInAs?: string | null } = {}
) {
  const user = userEvent.setup();
  const view = renderPortal({
    at,
    pages: PAGES,
    ...options,
    handlers: {
      'EventRegistration.listPublicEvents': () => [RUN, SWAP],
      'EventRegistration.getPublicEvent': ({ eventId }) =>
        structuredClone(eventId === SWAP_ID ? SWAP : RUN),
      'EventRegistration.listMyTickets': () => [ticket()],
      ...options.handlers,
    },
  });
  return { user, ...view };
}

type Calls = ReturnType<typeof open>['transport']['calls'];
const keys = (calls: Calls) => calls.map(call => call.key);
const signedInCalls = (calls: Calls) =>
  keys(calls).filter(key =>
    [
      'EventRegistration.registerMe',
      'EventRegistration.listMyTickets',
      'EventRegistration.cancelMyRegistration',
    ].includes(key)
  );

async function fillGuestForm(user: ReturnType<typeof userEvent.setup>) {
  await user.type(
    await screen.findByLabelText(
      new RegExp(en['portalEvents.register.firstName'])
    ),
    'Noa'
  );
  await user.type(
    screen.getByLabelText(new RegExp(en['portalEvents.register.lastName'])),
    'Park'
  );
  await user.type(
    screen.getByLabelText(new RegExp(en['portalEvents.register.email'])),
    'noa.park@example.org'
  );
}

const registerButton = () =>
  screen.findByRole('button', { name: en['portalEvents.register.go'] });

describe('portal Events pages', () => {
  it('lists Book Swap after publishing with its date, place, and spots left, and shows its General ticket', async () => {
    const { user, transport } = open('/events', { signedInAs: null });
    const table = await screen.findByRole('table', {
      name: en['portalEvents.list.caption'],
    });
    const swapRow = within(table).getByRole('row', { name: /Book Swap/ });
    expect(swapRow).toHaveTextContent('Main Library');
    expect(swapRow).toHaveTextContent('30');
    expect(within(table).getAllByRole('row')[1]).toHaveTextContent('Book Swap');
    await user.click(within(swapRow).getByRole('link', { name: 'Book Swap' }));
    expect(
      await screen.findByRole('heading', { name: 'Book Swap' })
    ).toBeInTheDocument();
    expect(screen.getByText('General')).toBeInTheDocument();
    expect(transport.calls[0]?.input).not.toHaveProperty('session');
    expect(signedInCalls(transport.calls)).toEqual([]);
  });

  it('lets a guest register for a free event and says to check email', async () => {
    const { user, transport } = open(eventPath(RUN_ID), { signedInAs: null });
    expect(
      await screen.findByText('A 5K <b>loop</b> around the lake.')
    ).toBeInTheDocument();
    await fillGuestForm(user);
    await user.click(await registerButton());
    expect(
      await screen.findByText(en['events.register.checkEmail'])
    ).toBeInTheDocument();
    const call = transport.calls.find(
      c => c.key === 'EventRegistration.registerPublic'
    );
    expect((call?.input as { request: RegistrationRequest }).request).toEqual({
      eventId: RUN_ID,
      attendees: [
        {
          firstName: 'Noa',
          lastName: 'Park',
          ticketTypeId: ADULT_ID,
          minor: false,
          sessionIds: [],
        },
      ],
      answers: [],
      email: 'noa.park@example.org',
      firstName: 'Noa',
      lastName: 'Park',
      joinWaitlist: false,
    });
    expect(signedInCalls(transport.calls)).toEqual([]);
  });

  it('asks a guest for every answer before it sends anything', async () => {
    const { user, transport } = open(eventPath(RUN_ID), { signedInAs: null });
    await user.click(await registerButton());
    expect(
      screen.getAllByText(en['portalEvents.register.required'])
    ).toHaveLength(3);
    expect(keys(transport.calls)).not.toContain(
      'EventRegistration.registerPublic'
    );
  });

  it.each([
    [
      'PW_Error_Evt_Registration_Closed',
      'eventRegistration.error.registrationClosed',
    ],
    ['PW_Error_Evt_Too_Young', 'eventRegistration.error.tooYoung'],
    ['PW_Error_Rate_Limited', 'shared.error.rateLimited'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)('shows %s in plain words on the form', async (label, key) => {
    const { user } = open(eventPath(RUN_ID), {
      signedInAs: null,
      failures: { 'EventRegistration.registerPublic': label },
    });
    await fillGuestForm(user);
    await user.click(await registerButton());
    expect(await screen.findByRole('alert')).toHaveTextContent(en[key]);
  });

  it('registers a signed-in volunteer in one click and shows the ticket under My tickets', async () => {
    const { user, transport } = open(eventPath(RUN_ID), {
      signedInAs: 'session-ana',
      handlers: {
        'EventRegistration.registerMe': () =>
          sample('RegistrationResult', {
            status: 'Registered',
            paymentRequired: false,
            ticketCode: 'K7Q2M9XA',
          }),
      },
    });
    expect(
      await screen.findByText(en['portalEvents.register.signedInHint'])
    ).toBeInTheDocument();
    expect(
      screen.queryByLabelText(new RegExp(en['portalEvents.register.email']))
    ).not.toBeInTheDocument();
    await user.click(await registerButton());
    expect(
      await screen.findByText(en['portalEvents.register.registered'])
    ).toBeInTheDocument();
    const request = (
      transport.calls.find(c => c.key === 'EventRegistration.registerMe')
        ?.input as { request: RegistrationRequest }
    ).request;
    expect(request.attendees[0]).toMatchObject({
      firstName: 'Ava',
      lastName: 'Reed',
    });
    expect(request.email).toBeNull();
    await user.click(
      screen.getByRole('link', {
        name: en['portalEvents.register.ticketsLink'],
      })
    );
    expect(await screen.findByText('K7Q2M9XA')).toBeInTheDocument();
  });

  it('offers the waitlist on a full event', async () => {
    const full = publicEvent({ spotsLeft: 0 });
    const { user, transport } = open(eventPath(RUN_ID), {
      signedInAs: 'session-ana',
      handlers: {
        'EventRegistration.getPublicEvent': () => full,
        'EventRegistration.registerMe': () =>
          sample('RegistrationResult', {
            status: 'Waitlisted',
            ticketCode: null,
          }),
      },
    });
    expect(
      await screen.findByText(en['portalEvents.register.full'])
    ).toBeInTheDocument();
    await user.click(
      screen.getByRole('button', { name: en['portalEvents.register.waitlist'] })
    );
    expect(
      await screen.findByText(en['portalEvents.register.waitlisted'])
    ).toBeInTheDocument();
    const call = transport.calls.find(
      c => c.key === 'EventRegistration.registerMe'
    );
    expect(
      (call?.input as { request: RegistrationRequest }).request.joinWaitlist
    ).toBe(true);
  });

  it('clears an expired session, shows Sign in, and calls nothing else signed-in', async () => {
    const { user, transport, session, router } = open(eventPath(RUN_ID), {
      signedInAs: 'expired-session',
      failures: { 'EventRegistration.registerMe': 'PW_Error_Not_Authorized' },
    });
    await user.click(await registerButton());
    await waitFor(() =>
      expect(router.state.location.pathname).toBe('/sign-in')
    );
    expect(session.get()).toBeNull();
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(signedInCalls(transport.calls)).toEqual([
      'EventRegistration.registerMe',
    ]);
  });

  it('sends a person with no session from My tickets to Sign in without calling it', async () => {
    const { transport, router } = open('/events/tickets', { signedInAs: null });
    await waitFor(() =>
      expect(router.state.location.pathname).toBe('/sign-in')
    );
    expect(signedInCalls(transport.calls)).toEqual([]);
  });

  it('says an unpublished event is not published yet', async () => {
    open(eventPath(RUN_ID), {
      signedInAs: null,
      failures: {
        'EventRegistration.getPublicEvent': 'PW_Error_Evt_Not_Published',
      },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['eventRegistration.error.notPublished']
    );
  });

  it('cancels a ticket from My tickets', async () => {
    const { user, transport } = open('/events/tickets', {
      signedInAs: 'session-ana',
      handlers: {
        'EventRegistration.cancelMyRegistration': () =>
          sample('RegistrationResult', { status: 'Cancelled' }),
      },
    });
    await user.click(
      await screen.findByRole('button', {
        name: en['portalEvents.tickets.cancelNamed'].replace(
          '{name}',
          'Spring Fun Run'
        ),
      })
    );
    expect(
      await screen.findByText(
        en['portalEvents.tickets.cancelled'].replace('{name}', 'Spring Fun Run')
      )
    ).toBeInTheDocument();
    expect(
      screen.getByText(en['portalEvents.status.cancelled'])
    ).toBeInTheDocument();
    expect(screen.queryByText('K7Q2M9XA')).not.toBeInTheDocument();
    expect(
      transport.calls.find(
        c => c.key === 'EventRegistration.cancelMyRegistration'
      )?.input
    ).toEqual({ registrationId: 'a0RPW00000000012AA' });
  });

  it('pages and sorts 200 events by keyboard, with no axe violations', async () => {
    const rows = Array.from({ length: 200 }, (_, i) =>
      publicEvent({
        eventId: `a0FPW${String(i).padStart(13, '0')}`,
        name: `Event ${String(i + 1).padStart(3, '0')}`,
        startsAt: new Date(Date.now() + (i + 1) * 3_600_000).toISOString(),
      })
    ).reverse();
    const { user } = open('/events', {
      signedInAs: null,
      handlers: { 'EventRegistration.listPublicEvents': () => rows },
    });
    const table = await screen.findByRole('table');
    const bodyRows = () => within(table).getAllByRole('row').slice(1);
    expect(bodyRows()).toHaveLength(EVENTS_PAGE_SIZE);
    expect(bodyRows()[0]).toHaveTextContent('Event 001');
    await expectNoAxeViolations();
    const next = screen.getByRole('button', {
      name: en['portalEvents.list.next'],
    });
    while (document.activeElement !== next) await user.tab();
    for (let page = 2; page <= 8; page++) await user.keyboard('{Enter}');
    expect(screen.getByText('Page 8 of 8')).toBeInTheDocument();
    expect(bodyRows().at(-1)).toHaveTextContent('Event 200');
    const sort = screen.getByRole('button', {
      name: en['portalEvents.list.latest'],
    });
    while (document.activeElement !== sort) await user.tab({ shift: true });
    await user.keyboard('{Enter}');
    expect(bodyRows()[0]).toHaveTextContent('Event 200');
  });

  it('sends the session only in the POST body of signed-in calls, never on public ones', async () => {
    const fetch = vi.fn(
      async () =>
        new Response(JSON.stringify({ accepted: true, messageKey: 'x' }), {
          status: 200,
        })
    );
    const transport = createFetchTransport({
      apiPath: '/volunteer',
      session: () => 'session-ana',
      fetch,
    });
    const request = signUpRequest(
      RUN,
      { firstName: 'Ana', lastName: 'Ruiz', email: '', ticketTypeId: ADULT_ID },
      true
    );
    await transport.invoke('EventRegistration.registerMe', { request });
    await transport.invoke('EventRegistration.registerPublic', { request });
    const [meUrl, meInit] = fetch.mock.calls[0] as unknown as [
      string,
      RequestInit,
    ];
    const [publicUrl, publicInit] = fetch.mock.calls[1] as unknown as [
      string,
      RequestInit,
    ];
    expect(meUrl).not.toContain('session-ana');
    expect(JSON.parse(meInit.body as string)).toHaveProperty(
      'session',
      'session-ana'
    );
    expect(publicUrl).not.toContain('session');
    expect(JSON.parse(publicInit.body as string)).not.toHaveProperty('session');
  });

  it('has every word in English and Spanish', () => {
    const own = Object.keys(en).filter(
      key =>
        key.startsWith('portalEvents.') || key === 'events.register.checkEmail'
    );
    expect(own.length).toBeGreaterThan(50);
    for (const key of own) expect(es[key as keyof typeof es]).toBeTruthy();
  });
});
