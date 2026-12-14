import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type PlacementHoursInput,
  type PlacementView,
  type TimeEntryView,
} from '@/api/generated';
import { sample, type MockTransportOptions } from '@/api/mocks';
import { toIsoDate } from '@/i18n';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import {
  checkHours,
  commitmentStatus,
  errorKey,
  PAGE_SIZE,
  sortCommitments,
} from './myCommitments';
import { route } from './route';

const PAGES = [route, ...TEST_PAGES.filter(page => page.path === 'sign-in')];
const idOf = (n: number) => `a0QPW${String(n).padStart(13, '0')}`;
const TODAY = toIsoDate(new Date());

function commitment(overrides: Partial<PlacementView> = {}): PlacementView {
  return sample('PlacementView', {
    placementId: idOf(1),
    contactName: 'Ava Reed',
    roleName: 'Mentor',
    scheduleText: 'Tuesdays 4 to 6 pm',
    startDate: '2026-09-01',
    endDate: '2027-06-30',
    status: 'Active',
    endReason: null,
    hoursThisTerm: 12,
    ...overrides,
  }) as PlacementView;
}

const MENTOR = commitment();
const DRIVER = commitment({
  placementId: idOf(2),
  roleName: 'Driver',
  status: 'Ended',
  endReason: 'Moved Away',
  endDate: '2026-12-01',
});

function open(options: MockTransportOptions = {}, rows = [MENTOR, DRIVER]) {
  return renderPortal({
    at: '/my-commitments',
    signedInAs: 'ava-key',
    pages: PAGES,
    ...options,
    handlers: {
      'Placements.listMyCommitments': () => structuredClone(rows),
      'Placements.logMyPlacementHours': (input: unknown) => {
        const { entry } = input as { entry: PlacementHoursInput };
        return sample('TimeEntryView', {
          workDate: entry.entryDate,
          hours: entry.hours,
          description: entry.description,
          status: 'Pending',
        }) as TimeEntryView;
      },
      ...options.handlers,
    },
  });
}

const callsOf = (
  transport: ReturnType<typeof renderPortal>['transport'],
  key: string
) => transport.calls.filter(call => call.key === key);

/** The table's body rows, after the header row. */
function bodyRows(table: HTMLElement): [HTMLElement, ...HTMLElement[]] {
  const [, first, ...rest] = within(table).getAllByRole('row');
  if (!first) throw new Error('The table has no rows.');
  return [first, ...rest];
}

async function openLogHours(role = 'Mentor') {
  const user = userEvent.setup();
  await user.click(
    await screen.findByRole('button', { name: `Log hours for ${role}` })
  );
  const box = within(await screen.findByRole('dialog'));
  return { user, box };
}

async function fillAndSend(
  user: ReturnType<typeof userEvent.setup>,
  box: ReturnType<typeof within>,
  hours = '3'
) {
  await user.type(box.getByLabelText(/^Hours/), hours);
  await user.type(box.getByLabelText(/What did you do/), 'Homework help');
  await user.click(box.getByRole('button', { name: 'Log hours' }));
}

describe('My roles (PLC-003)', () => {
  it('is a signed-in page at #/my-commitments in the menu', async () => {
    expect(route).toMatchObject({
      path: 'my-commitments',
      access: 'signedIn',
      menu: { labelKey: 'myCommitments.menu', icon: 'repeat' },
    });
    open();
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /My roles/ })
    ).toHaveAttribute('href', '/my-commitments');
  });

  it('renders the fixtures through listMyCommitments', async () => {
    const { transport, container } = renderPortal({
      at: '/my-commitments',
      signedInAs: 'ava-key',
      pages: PAGES,
    });
    expect(
      await screen.findByRole('heading', { level: 1, name: 'My roles' })
    ).toBeInTheDocument();
    expect(await screen.findByRole('table')).toBeInTheDocument();
    expect(callsOf(transport, 'Placements.listMyCommitments')).toHaveLength(1);
    await expectNoAxeViolations(container);
  });

  it('lists open roles first, with an ended role that takes no new hours', async () => {
    const { container } = open();
    const table = await screen.findByRole('table', { name: 'My roles (2)' });
    const [mentor, driver] = bodyRows(table);
    expect(within(mentor).getByRole('rowheader')).toHaveTextContent('Mentor');
    expect(mentor).toHaveTextContent('Active');
    expect(mentor).toHaveTextContent('Tuesdays 4 to 6 pm');
    expect(driver).toBeDefined();
    const ended = driver ?? mentor;
    expect(within(ended).getByRole('rowheader')).toHaveTextContent('Driver');
    expect(ended).toHaveTextContent('Ended');
    expect(ended).toHaveTextContent('No new hours');
    expect(within(ended).queryByRole('button')).toBeNull();
    await expectNoAxeViolations(container);
  });

  it('logs three hours through logMyPlacementHours and thanks the person', async () => {
    const { transport } = open();
    const { user, box } = await openLogHours();
    expect(box.getByLabelText(/Day you helped/)).toHaveValue(TODAY);
    await fillAndSend(user, box);
    await waitFor(() =>
      expect(callsOf(transport, 'Placements.logMyPlacementHours')).toHaveLength(
        1
      )
    );
    expect(
      callsOf(transport, 'Placements.logMyPlacementHours').map(c => c.input)
    ).toEqual([
      {
        entry: {
          placementId: MENTOR.placementId,
          entryDate: TODAY,
          hours: 3,
          description: 'Homework help',
        },
      },
    ]);
    const thanks = await screen.findByText(/Thanks, Ava Reed!/);
    expect(thanks).toHaveTextContent('Your 3 hours');
    expect(thanks).toHaveTextContent('waiting for approval');
    expect(screen.queryByRole('dialog')).toBeNull();
    await waitFor(() =>
      expect(callsOf(transport, 'Placements.listMyCommitments')).toHaveLength(2)
    );
  });

  it('says what to fix on the form and sends nothing', async () => {
    const { transport } = open();
    const { user, box } = await openLogHours();
    await user.clear(box.getByLabelText(/Day you helped/));
    await user.click(box.getByRole('button', { name: 'Log hours' }));
    expect(
      await box.findByText(en['myCommitments.form.needDate'])
    ).toBeInTheDocument();
    expect(box.getByText(en['myCommitments.form.needHours'])).toBeVisible();
    expect(box.getByText(en['myCommitments.form.needWhat'])).toBeVisible();
    expect(callsOf(transport, 'Placements.logMyPlacementHours')).toHaveLength(
      0
    );
  });

  it.each([
    ['PW_Error_Plc_Ended', 'placements.error.ended'],
    ['PW_Error_Hrs_Hours_Too_High', 'hours.error.hoursTooHigh'],
    ['PW_Error_Not_Found', 'shared.error.notFound'],
  ] as const)(
    'shows %s in plain words in the Log hours box',
    async (label, key) => {
      open({ failures: { 'Placements.logMyPlacementHours': label } });
      const { user, box } = await openLogHours();
      await fillAndSend(user, box, '30');
      expect(await box.findByRole('alert')).toHaveTextContent(en[key]);
      expect(screen.getByRole('dialog')).toBeInTheDocument();
    }
  );

  it('shows a refused list in plain words with Try again', async () => {
    open({
      failures: { 'Placements.listMyCommitments': 'PW_Error_Validation' },
    });
    expect(
      await screen.findByText(en['shared.error.validation'])
    ).toBeInTheDocument();
  });

  it('says what to do when there are no roles, with a button that does it', async () => {
    open({}, []);
    expect(
      await screen.findByText(en['myCommitments.empty'])
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /Find a shift/ })).toHaveAttribute(
      'href',
      '/shifts'
    );
  });

  it('keeps 200 roles usable: open first, paged, by keyboard', async () => {
    const many = Array.from({ length: 200 }, (_, n) =>
      commitment({
        placementId: idOf(100 + n),
        roleName: `Role ${String(n).padStart(3, '0')}`,
        status: n % 2 ? 'Ended' : 'Active',
      })
    );
    open({}, many);
    const table = await screen.findByRole('table', { name: 'My roles (200)' });
    const rows = bodyRows(table);
    expect(rows).toHaveLength(PAGE_SIZE);
    expect(rows[0]).toHaveTextContent('Role 000');
    expect(rows[0]).toHaveTextContent('Active');
    const pager = screen.getByRole('navigation', { name: 'Pages of roles' });
    expect(pager).toHaveTextContent('Page 1 of 8');
    const user = userEvent.setup();
    within(pager).getByRole('button', { name: /Next/ }).focus();
    await user.keyboard('{Enter}');
    expect(pager).toHaveTextContent('Page 2 of 8');
    expect(bodyRows(screen.getByRole('table'))[0]).toHaveTextContent(
      'Role 050'
    );
  });

  it('logs hours with the keyboard alone', async () => {
    const { transport } = open();
    const user = userEvent.setup();
    const button = await screen.findByRole('button', {
      name: 'Log hours for Mentor',
    });
    button.focus();
    await user.keyboard('{Enter}');
    const box = within(await screen.findByRole('dialog'));
    box.getByLabelText(/^Hours/).focus();
    await user.keyboard('2');
    await user.tab();
    expect(box.getByLabelText(/What did you do/)).toHaveFocus();
    await user.keyboard('Rides');
    box.getByRole('button', { name: 'Log hours' }).focus();
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(callsOf(transport, 'Placements.logMyPlacementHours')).toHaveLength(
        1
      )
    );
  });

  it('sends a signed-out visitor to Sign in without a signed-in call', async () => {
    const { router, transport } = renderPortal({
      at: '/my-commitments',
      pages: PAGES,
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(transport.calls.map(call => call.key)).not.toContain(
      'Placements.listMyCommitments'
    );
  });

  it('clears the stored session on a 401 and shows Sign in', async () => {
    const { router, session } = open({
      failures: { 'Placements.listMyCommitments': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('clears the session when logging hours answers 401', async () => {
    const { router, session } = open({
      failures: {
        'Placements.logMyPlacementHours': 'PW_Error_Not_Authorized',
      },
    });
    const { user, box } = await openLogHours();
    await fillAndSend(user, box);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('sends the session only in the POST body', async () => {
    const log = vi.spyOn(console, 'log');
    const fetch = vi.fn(async () => {
      return new Response(JSON.stringify([]), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => 'ava-secret-key',
        fetch: fetch as unknown as typeof globalThis.fetch,
      })
    );
    await client.placements.listMyCommitments();
    await client.placements.logMyPlacementHours({
      entry: {
        placementId: MENTOR.placementId,
        entryDate: TODAY,
        hours: 3,
        description: 'Homework help',
      },
    });
    expect(fetch).toHaveBeenCalledTimes(2);
    for (const [url, init] of fetch.mock.calls as unknown as [
      string,
      RequestInit,
    ][]) {
      expect(String(url)).not.toContain('ava-secret-key');
      expect(init.method).toBe('POST');
      expect(JSON.parse(String(init.body))).toMatchObject({
        session: 'ava-secret-key',
      });
    }
    expect(JSON.stringify(log.mock.calls)).not.toContain('ava-secret-key');
    log.mockRestore();
  });

  it('reads statuses, order, form checks, and errors plainly', () => {
    expect(commitmentStatus('Active').open).toBe(true);
    expect(commitmentStatus('Paused').open).toBe(true);
    expect(commitmentStatus('Ended').open).toBe(false);
    expect(commitmentStatus('Completed').open).toBe(false);
    expect(sortCommitments([DRIVER, MENTOR]).map(c => c.roleName)).toEqual([
      'Mentor',
      'Driver',
    ]);
    expect(
      checkHours(
        { entryDate: '2026-12-01', hours: '1.5', description: 'Rides' },
        '2026-12-13'
      )
    ).toEqual({});
    expect(
      checkHours(
        { entryDate: '2026-12-14', hours: '0', description: ' ' },
        '2026-12-13'
      )
    ).toEqual({
      entryDate: 'myCommitments.form.future',
      hours: 'myCommitments.form.needHours',
      description: 'myCommitments.form.needWhat',
    });
    expect(errorKey(new Error('boom'))).toBe('shared.error.unexpected');
  });
});
