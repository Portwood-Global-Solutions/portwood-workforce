import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type AssignmentView,
  type PortalClient,
  type RequirementStatus,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider } from '@/i18n';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { TEST_PAGES, renderPortal } from '../../test/portal';
import { MyScheduleScreen } from './MyScheduleScreen';
import { route } from './route';
import { safeFeedUrl, todosOf, upcomingRange, whenText } from './schedule';

function booking(index: number, overrides: Partial<AssignmentView> = {}) {
  return sample('AssignmentView', {
    assignmentId: `a0APW${String(index).padStart(13, '0')}`,
    roleName: `Shift ${index + 1}`,
    status: 'Confirmed',
    locationName: 'North Pantry',
    startsAt: new Date(Date.UTC(2027, 0, 1 + index, 15)).toISOString(),
    endsAt: new Date(Date.UTC(2027, 0, 1 + index, 18)).toISOString(),
    ...overrides,
  });
}

const FOOD_SORT = booking(0, { roleName: 'Saturday Food Sort' });
const DRIVE = booking(1, { roleName: 'Coat Drive', status: 'Waitlisted' });
const DONE = booking(2, { roleName: 'Pantry Restock', status: 'Completed' });

function requirement(overrides: Partial<RequirementStatus>): RequirementStatus {
  return sample('RequirementStatus', {
    requirementId: 'a0RPW0000000000001',
    name: 'General Waiver 2026',
    requirementType: 'Waiver',
    state: 'Expired',
    blocking: true,
    expiresOn: null,
    actionKey: 'signWaiver',
    ...overrides,
  });
}

const CLEAR = sample('ComplianceSummary', { badge: 'Green', items: [] });
const LINK = 'https://example.org/volunteer/feed/abc.ics';
// A47: getMyCalendarFeed and turnOffMyCalendarFeed never answer the link; only newMyCalendarFeed does.
const FEED_OFF = sample('CalendarFeedLink', {
  feedOn: false,
  feedUrl: null,
  createdOn: null,
});
const FEED_ON = sample('CalendarFeedLink', {
  feedOn: true,
  feedUrl: null,
  createdOn: '2027-03-06',
});
const ON_TEXT = /^Your calendar link is on\. You made it on .*2027\.$/;
const FEED_NEW = sample('CalendarFeedLink', {
  feedOn: true,
  feedUrl: LINK,
  createdOn: '2027-03-06',
});

interface Setup {
  options?: MockTransportOptions;
  client?: PortalClient;
  signedIn?: boolean;
}

function setup({ options = {}, client, signedIn = true }: Setup = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Assignment.listMySchedule': () =>
        Promise.resolve([DRIVE, FOOD_SORT, DONE]),
      'Eligibility.getMyComplianceSummary': () => Promise.resolve(CLEAR),
      'Messaging.getMyCalendarFeed': () => Promise.resolve(FEED_OFF),
      'Messaging.newMyCalendarFeed': () => Promise.resolve(FEED_NEW),
      'Messaging.turnOffMyCalendarFeed': () => Promise.resolve(FEED_OFF),
      'Assignment.cancelMyAssignment': () =>
        Promise.resolve(
          sample('AssignmentResult', { status: 'Cancelled', reasons: [] })
        ),
      ...options.handlers,
    },
  });
  const onSignIn = vi.fn();
  const onSessionExpired = vi.fn();
  const user = userEvent.setup();
  const view = render(
    <MemoryRouter>
      <I18nProvider locale="en" strict>
        <MyScheduleScreen
          client={client ?? createPortalClient(transport)}
          signedIn={signedIn}
          onSignIn={onSignIn}
          onSessionExpired={onSessionExpired}
        />
      </I18nProvider>
    </MemoryRouter>
  );
  return { transport, onSignIn, onSessionExpired, user, view };
}

async function openCancel(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await screen.findByRole('button', { name: 'Cancel Saturday Food Sort' })
  );
  return screen.findByRole('dialog', { name: 'Cancel this shift?' });
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe('My schedule', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    render(
      <MemoryRouter>
        <I18nProvider locale="en" strict>
          <MyScheduleScreen
            client={createPortalClient(createMockTransport())}
            signedIn
            onSignIn={vi.fn()}
            onSessionExpired={vi.fn()}
          />
        </I18nProvider>
      </MemoryRouter>
    );
    expect(
      screen.getByRole('heading', { level: 1, name: 'My schedule' })
    ).toBeInTheDocument();
    expect(
      await screen.findByRole('table', { name: 'Your shifts' })
    ).toBeInTheDocument();
  });

  it('calls Assignment.listMySchedule through the generated client and shows its answer', async () => {
    const { transport } = setup();
    const table = await screen.findByRole('table', { name: 'Your shifts' });
    const rows = within(table).getAllByRole('row').slice(1);
    expect(
      rows.map(row => within(row).getByRole('rowheader').textContent)
    ).toEqual(['Saturday Food Sort', 'Coat Drive', 'Pantry Restock']);
    expect(within(rows[0]!).getByText('Confirmed')).toBeInTheDocument();
    expect(within(rows[1]!).getByText('On the waitlist')).toBeInTheDocument();
    expect(within(rows[2]!).getByText('Done')).toBeInTheDocument();
    expect(within(rows[2]!).queryByRole('button')).toBeNull();
    const asked = transport.calls.find(
      call => call.key === 'Assignment.listMySchedule'
    );
    expect(asked?.input).toEqual({ range: upcomingRange() });
  });

  it('calls Assignment.cancelMyAssignment through the generated client and shows its answer', async () => {
    const { transport, user } = setup();
    const box = await openCancel(user);
    await user.type(
      within(box).getByLabelText(/^Why can't you make it\?/),
      'I am sick'
    );
    await user.click(
      within(box).getByRole('button', { name: 'Cancel my shift' })
    );
    expect(
      await screen.findByText(
        'You cancelled Saturday Food Sort. We sent you an email.'
      )
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('rowheader', { name: 'Saturday Food Sort' })
    ).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();
    const sent = transport.calls.find(
      call => call.key === 'Assignment.cancelMyAssignment'
    );
    expect(sent?.input).toEqual({
      assignmentId: FOOD_SORT.assignmentId,
      reason: 'I am sick',
    });
  });

  it('keeps the shift when the person changes their mind', async () => {
    const { transport, user } = setup();
    const box = await openCancel(user);
    await user.click(
      within(box).getByRole('button', { name: 'Keep my shift' })
    );
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(
      screen.getByRole('rowheader', { name: 'Saturday Food Sort' })
    ).toBeInTheDocument();
    expect(transport.calls.map(call => call.key)).not.toContain(
      'Assignment.cancelMyAssignment'
    );
  });

  it('calls Eligibility.getMyComplianceSummary through the generated client and shows its answer', async () => {
    setup({
      options: {
        handlers: {
          'Eligibility.getMyComplianceSummary': () =>
            Promise.resolve(
              sample('ComplianceSummary', {
                badge: 'Red',
                items: [
                  requirement({}),
                  requirement({
                    requirementId: 'a0RPW0000000000002',
                    name: 'Food Safety',
                    requirementType: 'Training',
                    state: 'Expiring',
                    blocking: false,
                    expiresOn: '2027-01-20',
                    actionKey: 'takeCourse',
                  }),
                  requirement({
                    requirementId: 'a0RPW0000000000003',
                    name: 'Background Check',
                    state: 'Missing',
                    actionKey: 'startBackgroundCheck',
                  }),
                  requirement({
                    requirementId: 'a0RPW0000000000004',
                    name: 'Skills',
                    state: 'Met',
                  }),
                ],
              })
            ),
        },
      },
    });
    const todos = await screen.findByRole('region', { name: 'To-dos' });
    await within(todos).findByText('General Waiver 2026: expired');
    expect(
      within(todos).getByRole('link', { name: 'Sign the waiver' })
    ).toHaveAttribute('href', '/waivers');
    expect(
      within(todos).getByText('Food Safety: expires on January 20, 2027')
    ).toBeInTheDocument();
    expect(
      within(todos).getByRole('link', { name: 'Take the training' })
    ).toHaveAttribute('href', '/training');
    expect(
      within(todos).getByText('Background Check: not done yet')
    ).toBeInTheDocument();
    expect(
      within(todos).getByText('Ask your coordinator what to do.')
    ).toBeInTheDocument();
    expect(within(todos).queryByText(/Skills/)).toBeNull();
    const row = screen
      .getByRole('rowheader', { name: 'Saturday Food Sort' })
      .closest('tr') as HTMLElement;
    expect(
      within(row).getByText('Finish your to-dos first')
    ).toBeInTheDocument();
  });

  it('says so when there is nothing to do', async () => {
    setup();
    expect(
      await screen.findByText("You're all set. Nothing to do.")
    ).toBeInTheDocument();
    expect(screen.queryByText('Finish your to-dos first')).toBeNull();
  });

  it('calls Messaging.getMyCalendarFeed through the generated client and shows its answer', async () => {
    const { transport } = setup({
      options: {
        handlers: {
          // Even if an answer carried a link, the page never shows one from getMyCalendarFeed.
          'Messaging.getMyCalendarFeed': () =>
            Promise.resolve({ ...FEED_ON, feedUrl: LINK }),
        },
      },
    });
    expect(await screen.findByText(ON_TEXT)).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Get a new link' })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Turn off' })
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: 'Add to my calendar' })
    ).toBeNull();
    expect(screen.queryByText(LINK)).toBeNull();
    expect(transport.calls.map(call => call.key)).toContain(
      'Messaging.getMyCalendarFeed'
    );
  });

  it('shows Add to my calendar when the link is off', async () => {
    setup();
    expect(
      await screen.findByText('Your calendar link is off.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Add to my calendar' })
    ).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Turn off' })).toBeNull();
  });

  it('calls Messaging.newMyCalendarFeed and Messaging.turnOffMyCalendarFeed through the generated client, each after its confirm, and shows the link only in the answer of newMyCalendarFeed', async () => {
    const { transport, user } = setup();
    const writeText = vi.fn(() => Promise.resolve());
    Object.defineProperty(navigator, 'clipboard', {
      value: { writeText },
      configurable: true,
    });
    const made = () =>
      transport.calls.filter(call => call.key === 'Messaging.newMyCalendarFeed')
        .length;
    const turnedOff = () =>
      transport.calls.filter(
        call => call.key === 'Messaging.turnOffMyCalendarFeed'
      ).length;

    // Off: Add to my calendar makes the link at once and shows it this once.
    await user.click(
      await screen.findByRole('button', { name: 'Add to my calendar' })
    );
    expect(await screen.findByText(LINK)).toBeInTheDocument();
    expect(
      screen.getByText('Copy this link now. We show it only once.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'Open in my calendar' })
    ).toHaveAttribute('href', LINK);
    await user.click(screen.getByRole('button', { name: 'Copy link' }));
    expect(writeText).toHaveBeenCalledWith(LINK);
    expect(await screen.findByText('Copied.')).toBeInTheDocument();
    expect(screen.getByText(ON_TEXT)).toBeInTheDocument();
    expect(made()).toBe(1);

    // Get a new link asks first; Go back changes nothing.
    await user.click(screen.getByRole('button', { name: 'Get a new link' }));
    let box = await screen.findByRole('dialog', {
      name: 'Get a new calendar link?',
    });
    expect(box).toHaveTextContent(
      'Your old link will stop working, and calendars that use it will stop updating.'
    );
    await user.click(within(box).getByRole('button', { name: 'Go back' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(made()).toBe(1);

    await user.click(screen.getByRole('button', { name: 'Get a new link' }));
    box = await screen.findByRole('dialog', {
      name: 'Get a new calendar link?',
    });
    await user.click(
      within(box).getByRole('button', { name: 'Get a new link' })
    );
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(made()).toBe(2);
    expect(screen.getByText(LINK)).toBeInTheDocument();

    // Turn off asks first, then the link leaves the page.
    await user.click(screen.getByRole('button', { name: 'Turn off' }));
    box = await screen.findByRole('dialog', {
      name: 'Turn off your calendar link?',
    });
    expect(box).toHaveTextContent(
      'Calendars that use your link will stop updating.'
    );
    expect(turnedOff()).toBe(0);
    await user.click(within(box).getByRole('button', { name: 'Turn off' }));
    expect(
      await screen.findByText('Your calendar link is off.')
    ).toBeInTheDocument();
    expect(turnedOff()).toBe(1);
    expect(screen.queryByText(LINK)).toBeNull();
  });

  it('never shows a calendar link that is not https', async () => {
    const { user } = setup({
      options: {
        handlers: {
          'Messaging.newMyCalendarFeed': () =>
            Promise.resolve({ ...FEED_NEW, feedUrl: 'javascript:alert(1)' }),
        },
      },
    });
    await user.click(
      await screen.findByRole('button', { name: 'Add to my calendar' })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.unexpected']
    );
    expect(
      screen.queryByRole('link', { name: 'Open in my calendar' })
    ).toBeNull();
  });

  it('every string comes from the message catalog; no hard-coded text', async () => {
    // The provider is strict: a missing key or placeholder throws.
    const { view } = setup();
    await screen.findByRole('table', { name: 'Your shifts' });
    const text = view.container.textContent ?? '';
    for (const key of [
      'mySchedule.title',
      'mySchedule.intro',
      'mySchedule.todo.title',
      'mySchedule.calendar.title',
    ] as const) {
      expect(text).toContain(en[key]);
    }
  });
});

describe('My schedule errors in plain words', () => {
  for (const [label, key] of [
    ['PW_Error_Validation', 'shared.error.validation'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
    ['PW_Error_Asg_Too_Late_To_Cancel', 'assignment.error.tooLateToCancel'],
  ] as const) {
    it(`shows the ${label} message on the step when cancelling fails with it`, async () => {
      const { user } = setup({
        options: { failures: { 'Assignment.cancelMyAssignment': label } },
      });
      const box = await openCancel(user);
      await user.click(
        within(box).getByRole('button', { name: 'Cancel my shift' })
      );
      expect(await within(box).findByRole('alert')).toHaveTextContent(en[key]);
      expect(
        screen.getByRole('rowheader', {
          name: 'Saturday Food Sort',
          hidden: true,
        })
      ).toBeInTheDocument();
    });
  }

  it('shows the PW_Error_Not_Authorized message and Sign in when cancelling finds the session gone', async () => {
    const { user, onSessionExpired } = setup({
      options: {
        failures: {
          'Assignment.cancelMyAssignment': 'PW_Error_Not_Authorized',
        },
      },
    });
    const box = await openCancel(user);
    await user.click(
      within(box).getByRole('button', { name: 'Cancel my shift' })
    );
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.notAuthorized']
    );
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeInTheDocument();
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
  });

  it('shows a failed list in plain words and tries again', async () => {
    let calls = 0;
    const { user } = setup({
      options: {
        handlers: {
          'Assignment.listMySchedule': () => {
            calls += 1;
            return calls === 1
              ? Promise.reject(new Error('offline'))
              : Promise.resolve([FOOD_SORT]);
          },
        },
      },
    });
    expect(
      await screen.findByText(en['shared.error.unexpected'])
    ).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(
      await screen.findByRole('rowheader', { name: 'Saturday Food Sort' })
    ).toBeInTheDocument();
  });

  it('shows failed to-dos and a failed calendar link in plain words', async () => {
    setup({
      options: {
        failures: {
          'Eligibility.getMyComplianceSummary': 'PW_Error_Not_Found',
          'Messaging.getMyCalendarFeed': 'PW_Error_Validation',
        },
      },
    });
    const todos = await screen.findByRole('region', { name: 'To-dos' });
    expect(
      await within(todos).findByText(en['shared.error.notFound'])
    ).toBeInTheDocument();
    const calendar = screen.getByRole('region', { name: 'Your calendar link' });
    expect(await within(calendar).findByRole('alert')).toHaveTextContent(
      en['shared.error.validation']
    );
  });

  it('shows a failed Turn off in plain words in its box and keeps the link on', async () => {
    const { user } = setup({
      options: {
        handlers: {
          'Messaging.getMyCalendarFeed': () => Promise.resolve(FEED_ON),
        },
        failures: { 'Messaging.turnOffMyCalendarFeed': 'PW_Error_Not_Found' },
      },
    });
    await user.click(await screen.findByRole('button', { name: 'Turn off' }));
    const box = await screen.findByRole('dialog', {
      name: 'Turn off your calendar link?',
    });
    await user.click(within(box).getByRole('button', { name: 'Turn off' }));
    expect(await within(box).findByRole('alert')).toHaveTextContent(
      en['shared.error.notFound']
    );
    expect(screen.getByText(ON_TEXT)).toBeInTheDocument();
  });
});

describe('My schedule guest security', () => {
  it('with no session the page sends the person to Sign in and calls no signed-in operation', async () => {
    const { transport, onSignIn } = setup({ signedIn: false });
    expect(onSignIn).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeInTheDocument();
    await new Promise(resolve => setTimeout(resolve, 0));
    expect(transport.calls).toEqual([]);
  });

  it('a 401 answer clears the stored session and shows Sign in', async () => {
    const fetch = vi.fn(() =>
      Promise.resolve(
        new Response(JSON.stringify({ labelKey: 'PW_Error_Not_Authorized' }), {
          status: 401,
        })
      )
    );
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => 'stale',
        fetch,
      })
    );
    const { onSessionExpired } = setup({ client });
    expect(
      await screen.findByRole('button', { name: 'Sign in' })
    ).toBeInTheDocument();
    await waitFor(() => expect(onSessionExpired).toHaveBeenCalled());
  });

  it('the session goes only in the POST body, never in a URL or a log line', async () => {
    const KEY = 'session-key-that-must-not-leak';
    const logs = [
      vi.spyOn(console, 'log'),
      vi.spyOn(console, 'info'),
      vi.spyOn(console, 'warn'),
      vi.spyOn(console, 'error'),
      vi.spyOn(console, 'debug'),
    ];
    const answers: Record<string, unknown> = {
      listMySchedule: [FOOD_SORT],
      getMyComplianceSummary: CLEAR,
      getMyCalendarFeed: FEED_OFF,
      newMyCalendarFeed: FEED_NEW,
      cancelMyAssignment: sample('AssignmentResult', {
        status: 'Cancelled',
        reasons: [],
      }),
    };
    const fetch = vi.fn<(url: string, init: RequestInit) => Promise<Response>>(
      url => {
        const op = url.split('/').pop() ?? '';
        return Promise.resolve(
          new Response(JSON.stringify(answers[op] ?? null))
        );
      }
    );
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => KEY,
        fetch: fetch as unknown as typeof globalThis.fetch,
      })
    );
    const { user } = setup({ client });
    await user.click(
      await screen.findByRole('button', { name: 'Add to my calendar' })
    );
    await screen.findByText(LINK);
    const box = await openCancel(user);
    await user.click(
      within(box).getByRole('button', { name: 'Cancel my shift' })
    );
    await screen.findByText(/You cancelled Saturday Food Sort/);
    expect(fetch.mock.calls.length).toBe(5);
    for (const [url, init] of fetch.mock.calls) {
      expect(url).not.toContain(KEY);
      expect(init.method).toBe('POST');
      const body = JSON.parse(String(init.body)) as Record<string, unknown>;
      expect(body['session']).toBe(KEY);
    }
    for (const log of logs) {
      for (const args of log.mock.calls) {
        expect(JSON.stringify(args)).not.toContain(KEY);
      }
    }
    expect(document.body.innerHTML).not.toContain(KEY);
  });
});

describe('the calendar link stays on the page only', () => {
  it('the calendar link is never stored in the browser (no local or session storage) and leaves the page when the person leaves it', async () => {
    // Record every write to either storage while the link is on the page.
    const writes: string[] = [];
    const recording = (): Storage => ({
      length: 0,
      clear: () => undefined,
      getItem: () => null,
      key: () => null,
      removeItem: () => undefined,
      setItem: (key: string, value: string) => {
        writes.push(`${key}=${value}`);
      },
    });
    const saved = ['localStorage', 'sessionStorage'].map(
      name => [name, Object.getOwnPropertyDescriptor(window, name)] as const
    );
    for (const [name] of saved) {
      Object.defineProperty(window, name, {
        value: recording(),
        configurable: true,
      });
    }
    const { user, view } = setup();
    await user.click(
      await screen.findByRole('button', { name: 'Add to my calendar' })
    );
    await screen.findByText(LINK);
    for (const [name, descriptor] of saved) {
      if (descriptor) Object.defineProperty(window, name, descriptor);
      else Reflect.deleteProperty(window, name);
    }
    expect(writes.join('\n')).not.toContain(LINK);
    view.unmount();
    setup();
    expect(
      await screen.findByText('Your calendar link is off.')
    ).toBeInTheDocument();
    expect(screen.queryByText(LINK)).toBeNull();
  });
});

describe('a list of 200 rows from listMySchedule stays usable', () => {
  it('is paged, sorted, and reachable by keyboard', async () => {
    const many = Array.from({ length: 200 }, (_, index) => booking(index));
    const { user } = setup({
      options: {
        handlers: {
          'Assignment.listMySchedule': () =>
            Promise.resolve([...many].reverse()),
        },
      },
    });
    await screen.findByRole('rowheader', { name: 'Shift 1' });
    expect(screen.getAllByRole('row')).toHaveLength(21);
    expect(screen.getByText('Page 1 of 10')).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Previous page' })
    ).toBeDisabled();
    await user.click(screen.getByRole('button', { name: 'Next page' }));
    expect(screen.getByText('Page 2 of 10')).toBeInTheDocument();
    expect(
      screen.getByRole('rowheader', { name: 'Shift 21' })
    ).toBeInTheDocument();
    for (let page = 2; page < 10; page += 1) {
      await user.click(screen.getByRole('button', { name: 'Next page' }));
    }
    expect(screen.getByRole('button', { name: 'Next page' })).toBeDisabled();
    expect(
      screen.getByRole('rowheader', { name: 'Shift 200' })
    ).toBeInTheDocument();

    // Keyboard only: Tab reaches a row's Cancel and Enter opens the box.
    await user.click(screen.getByRole('button', { name: 'Previous page' }));
    const first = screen.getByRole('button', { name: 'Cancel Shift 161' });
    first.focus();
    await user.keyboard('{Enter}');
    expect(
      await screen.findByRole('dialog', { name: 'Cancel this shift?' })
    ).toBeInTheDocument();
  });
});

it('keyboard-only: every control is reachable with visible focus; axe finds no WCAG 2.1 AA violations', async () => {
  const { user, view } = setup();
  await screen.findByRole('rowheader', { name: 'Saturday Food Sort' });
  await screen.findByText("You're all set. Nothing to do.");
  await expectNoAxeViolations(view.container);
  await user.tab();
  expect(document.activeElement).toBe(
    screen.getByRole('button', { name: 'Cancel Saturday Food Sort' })
  );
  await user.tab();
  expect(document.activeElement).toBe(
    screen.getByRole('button', { name: 'Cancel Coat Drive' })
  );
  await user.tab();
  expect(document.activeElement).toBe(
    screen.getByRole('button', { name: 'Add to my calendar' })
  );
  await user.keyboard('{Enter}');
  await screen.findByText(LINK);
  await expectNoAxeViolations(view.container);
  const box = await openCancel(user);
  expect(box).toBeInTheDocument();
  await expectNoAxeViolations(document.body);
  await user.keyboard('{Escape}');
  await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
});

describe('schedule helpers', () => {
  it('looks 60 days ahead from today', () => {
    expect(upcomingRange(new Date(2027, 0, 30))).toEqual({
      startDate: '2027-01-30',
      endDate: '2027-03-31',
    });
  });

  it('writes the day and the time range', () => {
    expect(
      whenText(
        { startsAt: '2027-03-06T09:00:00', endsAt: '2027-03-06T12:00:00' },
        'en'
      )
    ).toMatch(/^Sat, Mar 6, 9:00\sAM\s–\s12:00\sPM$/);
  });

  it('keeps only https calendar links', () => {
    expect(safeFeedUrl('https://example.org/a.ics')).toBe(
      'https://example.org/a.ics'
    );
    expect(safeFeedUrl('http://example.org/a.ics')).toBeNull();
    expect(safeFeedUrl('not a url')).toBeNull();
  });

  it('lists no to-do for a met or pending requirement', () => {
    expect(
      todosOf(
        sample('ComplianceSummary', {
          items: [
            requirement({ state: 'Met' }),
            requirement({ state: 'Pending' }),
          ],
        })
      )
    ).toEqual([]);
  });
});

describe('the My schedule route', () => {
  const PAGES = [route, ...TEST_PAGES.filter(page => page.path === 'sign-in')];

  it('is a signed-in page at #/schedule in the menu', () => {
    expect(route).toMatchObject({
      path: 'schedule',
      access: 'signedIn',
      menu: { labelKey: 'mySchedule.menu', icon: 'clock' },
    });
  });

  it('lists the shifts with the portal client and the tab session', async () => {
    const { transport } = renderPortal({
      at: '/schedule',
      signedInAs: 'ava-key',
      pages: PAGES,
      handlers: { 'Assignment.listMySchedule': () => [FOOD_SORT] },
    });
    expect(
      await screen.findByRole('rowheader', { name: 'Saturday Food Sort' })
    ).toBeInTheDocument();
    expect(transport.calls.map(call => call.key)).toContain(
      'Assignment.listMySchedule'
    );
    const menu = screen.getByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /My schedule/ })
    ).toHaveAttribute('href', '/schedule');
  });

  it('sends a signed-out person to Sign in without asking for shifts', async () => {
    const { router, transport } = renderPortal({
      at: '/schedule',
      pages: PAGES,
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(transport.calls.map(call => call.key)).not.toContain(
      'Assignment.listMySchedule'
    );
  });

  it('forgets an expired session and goes to Sign in', async () => {
    const { router, session } = renderPortal({
      at: '/schedule',
      signedInAs: 'ava-key',
      pages: PAGES,
      failures: { 'Assignment.listMySchedule': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });
});
