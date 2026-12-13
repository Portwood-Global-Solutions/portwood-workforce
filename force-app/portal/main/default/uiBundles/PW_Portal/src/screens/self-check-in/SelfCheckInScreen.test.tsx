import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  createFetchTransport,
  createPortalClient,
  PwApiError,
  type PortalClient,
} from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import { I18nProvider, type Locale } from '@/i18n';
import { SelfCheckInScreen } from './SelfCheckInScreen';
import {
  CODE_KEY,
  cleanCode,
  locateWithBrowser,
  type Locate,
} from './selfCheckIn';

const CODE = 'SORT-7Q2X';
const CHECKED_IN = sample('RosterActionResult', {
  status: 'Checked In',
  checkedInAt: new Date(2027, 0, 15, 9, 5).toISOString(),
  errorKey: null,
});

interface Setup {
  options?: MockTransportOptions;
  client?: PortalClient;
  signedIn?: boolean;
  code?: string | null;
  locale?: Locale;
  locate?: Locate;
}

function setup({
  options = {},
  client,
  signedIn = true,
  code = CODE,
  locale = 'en',
  locate,
}: Setup = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'Hours.selfCheckIn': () => Promise.resolve(CHECKED_IN),
      ...options.handlers,
    },
  });
  const onSignIn = vi.fn();
  const onSessionExpired = vi.fn();
  const user = userEvent.setup();
  const view = render(
    <I18nProvider locale={locale} strict>
      <SelfCheckInScreen
        client={client ?? createPortalClient(transport)}
        signedIn={signedIn}
        code={code}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
        locate={locate}
      />
    </I18nProvider>
  );
  return { transport, onSignIn, onSessionExpired, user, view };
}

const checkIns = (transport: ReturnType<typeof createMockTransport>) =>
  transport.calls.filter(call => call.key === 'Hours.selfCheckIn');

const tap = (user: ReturnType<typeof userEvent.setup>, name: string) =>
  user.click(screen.getByRole('button', { name }));

afterEach(() => sessionStorage.clear());

describe('Check yourself in with a QR code (HRS-008)', () => {
  it('a volunteer scans the code and is checked in through selfCheckIn', async () => {
    const { transport, user } = setup();
    expect(screen.getByLabelText(/^Check-in code/)).toHaveValue(CODE);
    await tap(user, 'Check in');
    expect(
      await screen.findByText('You are checked in. Have a great shift!')
    ).toBeInTheDocument();
    expect(screen.getByText(/^Checked in at 9:05/)).toBeInTheDocument();
    expect(checkIns(transport)[0]?.input).toEqual({
      request: { shiftCode: CODE, latitude: null, longitude: null },
    });
  });

  it.each([
    [
      'PW_Error_Hrs_Shift_Not_Today',
      'You can only check people in on the day of the shift.',
    ],
    [
      'PW_Error_Hrs_Bad_Code',
      "That code didn't work. Ask the shift lead for the code.",
    ],
    ['PW_Error_Rate_Limited', /./],
  ])('shows the %s message in plain words', async (labelKey, words) => {
    const { user } = setup({
      options: { failures: { 'Hours.selfCheckIn': labelKey } },
    });
    await tap(user, 'Check in');
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).toMatch(words);
    expect(alert.textContent).not.toMatch(/PW_Error|[{}]/);
  });

  it('asks for the place only when the shift checks it, and refuses a check-in far from the site', async () => {
    const locate = vi.fn(() =>
      Promise.resolve({ latitude: 42.9, longitude: -85.7 })
    );
    const { transport, user } = setup({
      locate,
      options: { failures: { 'Hours.selfCheckIn': 'PW_Error_Hrs_Too_Far' } },
    });
    await tap(user, 'Check in');
    expect(locate).not.toHaveBeenCalled();
    await tap(user, 'Share my place and check in');
    expect(
      await screen.findByText('You need to be at the location to check in.')
    ).toBeInTheDocument();
    expect(locate).toHaveBeenCalledTimes(1);
    expect(checkIns(transport).map(call => call.input)).toEqual([
      { request: { shiftCode: CODE, latitude: null, longitude: null } },
      { request: { shiftCode: CODE, latitude: 42.9, longitude: -85.7 } },
    ]);
  });

  it('checks in once the place is shared and close enough', async () => {
    const { transport, user } = setup({
      locate: () => Promise.resolve({ latitude: 1, longitude: 2 }),
      options: {
        handlers: {
          'Hours.selfCheckIn': ({ request }) =>
            request.latitude == null
              ? Promise.reject(
                  new PwApiError('PW_Error_Hrs_Too_Far', 'Hours.selfCheckIn')
                )
              : Promise.resolve(CHECKED_IN),
        },
      },
    });
    await tap(user, 'Check in');
    await tap(user, 'Share my place and check in');
    expect(
      await screen.findByText('You are checked in. Have a great shift!')
    ).toBeInTheDocument();
    expect(checkIns(transport)).toHaveLength(2);
  });

  it('shows a plain message for an answer it does not know', async () => {
    const { user } = setup({
      options: {
        handlers: {
          'Hours.selfCheckIn': () => Promise.reject(new Error('network')),
        },
      },
    });
    await tap(user, 'Check in');
    expect((await screen.findByRole('alert')).textContent).not.toMatch(
      /network|PW_Error/
    );
  });

  it('says so when the browser gives no place', async () => {
    const { user } = setup({
      locate: () => Promise.reject(new Error('denied')),
      options: { failures: { 'Hours.selfCheckIn': 'PW_Error_Hrs_Too_Far' } },
    });
    await tap(user, 'Check in');
    await tap(user, 'Share my place and check in');
    expect(
      await screen.findByText(
        'We could not get your place. Turn on location for this site, then try again.'
      )
    ).toBeInTheDocument();
  });

  it('treats already checked in as done', async () => {
    const { user } = setup({
      options: {
        failures: { 'Hours.selfCheckIn': 'PW_Error_Hrs_Already_Checked_In' },
      },
    });
    await tap(user, 'Check in');
    expect(
      await screen.findByText('You are checked in. Have a great shift!')
    ).toBeInTheDocument();
    expect(screen.queryByText(/^Checked in at/)).toBeNull();
  });

  it('asks for a code before calling, and rejects one that cannot be a code', async () => {
    const { transport, user } = setup({ code: null });
    await tap(user, 'Check in');
    expect(
      screen.getByText('Type the code from the poster.')
    ).toBeInTheDocument();
    await user.type(screen.getByLabelText(/^Check-in code/), 'bad code!');
    await tap(user, 'Check in');
    expect(
      screen.getByText('Type the code from the poster.')
    ).toBeInTheDocument();
    expect(checkIns(transport)).toHaveLength(0);
    expect(cleanCode(' sort-7q2x ')).toBe(CODE);
    expect(cleanCode('x'.repeat(65))).toBeNull();
  });

  it('with no session sends the person to Sign in, keeps the code, and calls nothing', async () => {
    const first = setup({ signedIn: false });
    expect(first.onSignIn).toHaveBeenCalledTimes(1);
    expect(sessionStorage.getItem(CODE_KEY)).toBe(CODE);
    expect(first.transport.calls).toHaveLength(0);
    await tap(first.user, 'Sign in');
    expect(first.onSignIn).toHaveBeenCalledTimes(2);
    first.view.unmount();

    const back = setup({ code: null });
    expect(screen.getByLabelText(/^Check-in code/)).toHaveValue(CODE);
    await tap(back.user, 'Check in');
    await screen.findByText('You are checked in. Have a great shift!');
    expect(sessionStorage.getItem(CODE_KEY)).toBeNull();
  });

  it('a 401 answer clears the stored session, keeps the code, and shows Sign in', async () => {
    const { onSessionExpired, user } = setup({
      options: { failures: { 'Hours.selfCheckIn': 'PW_Error_Not_Authorized' } },
    });
    await tap(user, 'Check in');
    expect(
      await screen.findByRole('button', { name: 'Sign in' })
    ).toBeInTheDocument();
    expect(onSessionExpired).toHaveBeenCalledTimes(1);
    expect(sessionStorage.getItem(CODE_KEY)).toBe(CODE);
  });

  it('sends the session and the code only in the POST body, never in a URL or a log line', async () => {
    const SESSION = 'session-key-456';
    const fetchMock = vi.fn(
      async () =>
        new Response(JSON.stringify(CHECKED_IN), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        })
    );
    const client = createPortalClient(
      createFetchTransport({
        apiPath: '/volunteer',
        session: () => SESSION,
        fetch: fetchMock as unknown as typeof fetch,
      })
    );
    const logs = [
      vi.spyOn(console, 'log'),
      vi.spyOn(console, 'info'),
      vi.spyOn(console, 'error'),
    ];
    const { user } = setup({ client });
    await tap(user, 'Check in');
    await screen.findByText('You are checked in. Have a great shift!');
    const [url, init] = fetchMock.mock.calls[0] as unknown as [
      string,
      RequestInit,
    ];
    expect(url).not.toContain(SESSION);
    expect(url).not.toContain(CODE);
    expect(init.method).toBe('POST');
    expect(JSON.parse(String(init.body))).toMatchObject({
      session: SESSION,
      request: { shiftCode: CODE },
    });
    const logged = logs.flatMap(spy => spy.mock.calls.flat()).join(' ');
    expect(logged).not.toContain(SESSION);
    expect(logged).not.toContain(CODE);
  });

  it('works by keyboard alone with no axe violations', async () => {
    const { transport, user, view } = setup({ code: null });
    const results = await axe.run(view.container, {
      rules: { 'color-contrast': { enabled: false } },
    });
    expect(results.violations.map(v => v.id)).toEqual([]);
    await user.tab();
    expect(document.activeElement).toBe(
      screen.getByLabelText(/^Check-in code/)
    );
    await user.keyboard(CODE);
    await user.keyboard('{Enter}');
    await screen.findByText('You are checked in. Have a great shift!');
    expect(checkIns(transport)).toHaveLength(1);
  });

  it('takes every word from the message catalog, in Spanish too', async () => {
    setup({ locale: 'es' });
    expect(
      screen.getByRole('heading', { level: 1, name: 'Registrar llegada' })
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(screen.getByLabelText(/^Código de llegada/)).toBeInTheDocument()
    );
  });

  it('asks the browser for the place only through geolocation, and fails without it', async () => {
    const getCurrentPosition = vi.fn((done: PositionCallback) =>
      done({ coords: { latitude: 3, longitude: 4 } } as GeolocationPosition)
    );
    vi.stubGlobal('navigator', { geolocation: { getCurrentPosition } });
    await expect(locateWithBrowser()).resolves.toEqual({
      latitude: 3,
      longitude: 4,
    });
    vi.stubGlobal('navigator', {});
    await expect(locateWithBrowser()).rejects.toThrow();
    vi.unstubAllGlobals();
  });
});
