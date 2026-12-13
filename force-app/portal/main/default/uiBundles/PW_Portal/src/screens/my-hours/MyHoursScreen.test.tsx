import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  type PortalClient,
  type TimeEntryView,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider, type Locale } from '@/i18n';
import { MyHoursScreen } from './MyHoursScreen';
import { checkAnswers } from './myHours';

// Friday, January 15, 2027
const TODAY = new Date(2027, 0, 15);

const TOTALS = sample('HoursTotals', {
  hoursThisYear: 12,
  lifetimeHours: 40,
  shiftsCompleted: 6,
});

function lines(count: number): TimeEntryView[] {
  return Array.from({ length: count }, (_, index) =>
    sample('TimeEntryView', {
      recordId: `a2NPW${String(index).padStart(13, '0')}`,
      workDate: `2027-01-${String((index % 14) + 1).padStart(2, '0')}`,
      hours: 1 + (index % 4),
      programName: `Program ${index + 1}`,
      status: (['Approved', 'Pending', 'Rejected'] as const)[index % 3],
    })
  );
}

interface Setup {
  options?: MockTransportOptions;
  client?: PortalClient;
  signedIn?: boolean;
  locale?: Locale;
  rows?: TimeEntryView[];
}

function setup({
  options = {},
  client,
  signedIn = true,
  locale = 'en',
  rows = lines(4),
}: Setup = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Hours.getMyHoursTotals': () => Promise.resolve(TOTALS),
      'Hours.listMyHours': () => Promise.resolve(rows),
      'Hours.submitTimeEntry': ({ entry }) =>
        Promise.resolve(
          sample('TimeEntryView', {
            recordId: 'a2NPW9999999999999',
            workDate: entry.entryDate,
            hours: entry.hours,
            description: entry.description,
            programName: null,
            status: 'Pending',
          })
        ),
      ...options.handlers,
    },
  });
  const onSignIn = vi.fn();
  const onSessionExpired = vi.fn();
  const user = userEvent.setup();
  const view = render(
    <I18nProvider locale={locale} strict>
      <MyHoursScreen
        client={client ?? createPortalClient(transport)}
        signedIn={signedIn}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
        today={TODAY}
      />
    </I18nProvider>
  );
  return { transport, onSignIn, onSessionExpired, user, view };
}

const callsTo = (
  transport: ReturnType<typeof createMockTransport>,
  key: string
) => transport.calls.filter(call => call.key === key);

const rows = () => screen.getAllByRole('row').slice(1);

async function openForm(user: ReturnType<typeof userEvent.setup>) {
  await user.click(await screen.findByRole('button', { name: 'Add hours' }));
}

async function fillForm(
  user: ReturnType<typeof userEvent.setup>,
  answers: { date?: string; hours?: string; what?: string }
) {
  if (answers.date !== undefined) {
    const date = screen.getByLabelText('Day of the work');
    await user.clear(date);
    if (answers.date) await user.type(date, answers.date);
  }
  if (answers.hours)
    await user.type(
      document.querySelector<HTMLInputElement>('input[name="hours"]')!,
      answers.hours
    );
  if (answers.what)
    await user.type(screen.getByLabelText('What did you do?'), answers.what);
  await user.click(screen.getByRole('button', { name: 'Send' }));
}

describe('My hours (HRS-007)', () => {
  it('shows the totals from getMyHoursTotals and the lines from listMyHours', async () => {
    const { transport } = setup();
    expect(await screen.findByText('12')).toBeInTheDocument();
    expect(screen.getByText('40')).toBeInTheDocument();
    expect(screen.getByText('Hours this year')).toBeInTheDocument();
    expect(rows()).toHaveLength(4);
    expect(callsTo(transport, 'Hours.listMyHours')[0]?.input).toEqual({
      range: { startDate: '2027-01-01', endDate: '2027-01-15' },
    });
    expect(callsTo(transport, 'Hours.getMyHoursTotals')).toHaveLength(1);
  });

  it('says pending hours are waiting, in words and an icon, and keeps them out of the totals', async () => {
    setup({ rows: lines(2) });
    await screen.findByText('Hours this year');
    const pending = rows().find(row =>
      within(row).queryByText('Waiting for approval')
    );
    expect(pending).toBeDefined();
    const badge = within(pending!).getByText(
      'Waiting for approval'
    ).parentElement!;
    expect(badge.querySelector('svg')).not.toBeNull();
    expect(
      screen.getByText(
        'Hours still waiting for approval are not in these totals yet.'
      )
    ).toBeInTheDocument();
  });

  it('sends off-site hours through submitTimeEntry and puts the new line on top', async () => {
    const { transport, user } = setup();
    await openForm(user);
    await fillForm(user, {
      date: '2027-01-14',
      hours: '2',
      what: 'Phone mentoring call',
    });
    expect(
      await screen.findByText('Thanks! Your hours are waiting for approval.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.submitTimeEntry')[0]?.input).toEqual({
      entry: {
        programId: null,
        placementId: null,
        entryDate: '2027-01-14',
        hours: 2,
        description: 'Phone mentoring call',
      },
    });
    const first = rows()[0]!;
    expect(within(first).getByText('Phone mentoring call')).toBeInTheDocument();
    expect(within(first).getByText('Waiting for approval')).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Add hours' })
    ).toBeInTheDocument();
  });

  it('checks the form before sending anything', async () => {
    const { transport, user } = setup();
    await openForm(user);
    await fillForm(user, { date: '' });
    expect(screen.getByText('Pick the day of the work.')).toBeInTheDocument();
    expect(
      screen.getByText('Type how many hours, like 2 or 1.5.')
    ).toBeInTheDocument();
    expect(
      screen.getByText('Say what you did in a few words.')
    ).toBeInTheDocument();
    expect(callsTo(transport, 'Hours.submitTimeEntry')).toHaveLength(0);
    expect(
      checkAnswers({ workDate: '2027-01-16', hours: '25', what: 'x' }, TODAY)
    ).toEqual({
      workDate: 'hours.mine.add.future',
      hours: 'hours.error.hoursTooHigh',
    });
  });

  it('shows the PW_Error_Hrs_Hours_Too_High message on the hours field', async () => {
    const { user } = setup({
      options: {
        failures: { 'Hours.submitTimeEntry': 'PW_Error_Hrs_Hours_Too_High' },
      },
    });
    await openForm(user);
    await fillForm(user, { hours: '11', what: 'Long day' });
    expect(
      await screen.findByText('That is more hours than fit in one day.')
    ).toBeInTheDocument();
  });

  it('shows the PW_Error_Validation message in plain words on the form', async () => {
    const { user } = setup({
      options: { failures: { 'Hours.submitTimeEntry': 'PW_Error_Validation' } },
    });
    await openForm(user);
    await fillForm(user, { hours: '1', what: 'Help' });
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).not.toMatch(/PW_Error|[{}]/);
    expect(screen.getByRole('button', { name: 'Send' })).toBeInTheDocument();
  });

  it('closes the form with Cancel and sends nothing', async () => {
    const { transport, user } = setup();
    await openForm(user);
    await user.click(screen.getByRole('button', { name: 'Cancel' }));
    expect(screen.queryByRole('button', { name: 'Send' })).toBeNull();
    expect(callsTo(transport, 'Hours.submitTimeEntry')).toHaveLength(0);
  });

  it('with no session sends the person to Sign in and calls no signed-in operation', async () => {
    const { transport, onSignIn, user } = setup({ signedIn: false });
    expect(onSignIn).toHaveBeenCalledTimes(1);
    expect(screen.getByText('Sign in to see your hours.')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Sign in' }));
    expect(onSignIn).toHaveBeenCalledTimes(2);
    expect(transport.calls).toHaveLength(0);
  });

  it('a 401 answer clears the stored session and shows Sign in', async () => {
    const { onSessionExpired } = setup({
      options: { failures: { 'Hours.listMyHours': 'PW_Error_Not_Authorized' } },
    });
    expect(
      await screen.findByRole('button', { name: 'Sign in' })
    ).toBeInTheDocument();
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('alert').textContent).not.toMatch(/PW_Error/);
  });

  it('a 401 on Send clears the session too', async () => {
    const { onSessionExpired, user } = setup({
      options: {
        failures: { 'Hours.submitTimeEntry': 'PW_Error_Not_Authorized' },
      },
    });
    await openForm(user);
    await fillForm(user, { hours: '1', what: 'Help' });
    await waitFor(() => expect(onSessionExpired).toHaveBeenCalledTimes(1));
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeInTheDocument();
  });

  it('sends the session only in the POST body, never in a URL', async () => {
    const SESSION = 'session-key-123';
    const fetchMock = vi.fn(async (_url: string, init: RequestInit) => {
      const body = JSON.parse(String(init.body)) as Record<string, unknown>;
      const answer = 'range' in body ? [] : TOTALS;
      return new Response(JSON.stringify(answer), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => SESSION,
        fetch: fetchMock as unknown as typeof fetch,
      })
    );
    const log = vi.spyOn(console, 'log');
    setup({ client });
    await screen.findByText('Hours this year');
    expect(fetchMock).toHaveBeenCalledTimes(2);
    for (const [url, init] of fetchMock.mock.calls) {
      expect(url).not.toContain(SESSION);
      expect(init.method).toBe('POST');
      expect(JSON.parse(String(init.body))).toMatchObject({ session: SESSION });
    }
    expect(log.mock.calls.flat().join(' ')).not.toContain(SESSION);
  });

  it('shows a failed load in plain words and tries again', async () => {
    const { transport, user } = setup({
      options: {
        failures: { 'Hours.getMyHoursTotals': 'PW_Error_Validation' },
      },
    });
    await screen.findByRole('alert');
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    await waitFor(() =>
      expect(callsTo(transport, 'Hours.getMyHoursTotals')).toHaveLength(2)
    );
  });

  it('keeps a list of 200 lines usable: paged and reachable by keyboard', async () => {
    const { user } = setup({ rows: lines(200) });
    await screen.findByText('Hours this year');
    expect(rows()).toHaveLength(20);
    expect(screen.getByText('Page 1 of 10')).toBeInTheDocument();
    const older = screen.getByRole('button', { name: 'Older hours' });
    older.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 10')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Newer hours' }));
    expect(screen.getByText('Page 1 of 10')).toBeInTheDocument();
    expect(
      within(rows()[0]!).getAllByRole('rowheader')[0]?.textContent
    ).toMatch(/14/);
  });

  it('works by keyboard alone with no axe violations', async () => {
    const { transport, user, view } = setup();
    await screen.findByText('Hours this year');
    const results = await axe.run(view.container, {
      rules: { 'color-contrast': { enabled: false } },
    });
    expect(results.violations.map(v => v.id)).toEqual([]);
    const add = screen.getByRole('button', { name: 'Add hours' });
    let guard = 0;
    while (document.activeElement !== add && guard++ < 20) await user.tab();
    expect(document.activeElement).toBe(add);
    await user.keyboard('{Enter}');
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByLabelText('Day of the work')
    );
    await user.tab();
    await user.keyboard('3');
    await user.tab();
    await user.keyboard('Garden work');
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByRole('button', { name: 'Send' })
    );
    await user.keyboard('{Enter}');
    await waitFor(() =>
      expect(callsTo(transport, 'Hours.submitTimeEntry')).toHaveLength(1)
    );
  });

  it('takes every word from the message catalog, in Spanish too', async () => {
    setup({ locale: 'es' });
    expect(await screen.findByText('Horas este año')).toBeInTheDocument();
    expect(
      screen.getByRole('heading', { level: 1, name: 'Mis horas' })
    ).toBeInTheDocument();
  });
});
