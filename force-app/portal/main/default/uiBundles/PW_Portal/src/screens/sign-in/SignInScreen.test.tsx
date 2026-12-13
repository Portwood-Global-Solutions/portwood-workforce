import { StrictMode } from 'react';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { describe, expect, it, vi } from 'vitest';
import { createTranslator, I18nProvider } from '@/i18n';
import {
  createFetchTransport,
  createPortalClient,
  PwApiError,
  type PortalSessionInfo,
} from '@/api/generated';
import { createMockTransport, sample } from '@/api/mocks';
import { SignInScreen, type SignInOperations } from './SignInScreen';
import { describeDevice, takeLinkKey, type AddressBar } from './signInAddress';

const { t } = createTranslator('en', { strict: true });
const CHROME_ON_WINDOWS =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
const LINK_KEY = 'a'.repeat(64);
const EMAIL = sample('SignInRequest').email;

/** The public identity operations on the generated mock transport. */
function mockIdentity(options: Parameters<typeof createMockTransport>[0] = {}) {
  const transport = createMockTransport({
    ...options,
    handlers: {
      'PortalIdentity.requestSignIn': () =>
        sample('SignInAck', { codeLength: 8 }),
      ...options.handlers,
    },
  });
  return { transport, identity: createPortalClient(transport).portalIdentity };
}

function renderSignIn(
  identity: SignInOperations,
  props: {
    linkKey?: string | null;
    onSignedIn?: (s: PortalSessionInfo) => void;
  } = {}
) {
  const onSignedIn = props.onSignedIn ?? vi.fn();
  const result = render(
    <StrictMode>
      <I18nProvider locale="en" strict>
        <SignInScreen
          identity={identity}
          onSignedIn={onSignedIn}
          linkKey={props.linkKey}
          userAgent={CHROME_ON_WINDOWS}
        />
      </I18nProvider>
    </StrictMode>
  );
  return { ...result, onSignedIn };
}

async function expectNoAxeViolations() {
  const results = await axe.run(document.body, {
    rules: { 'color-contrast': { enabled: false } },
  });
  expect(results.violations.map(v => v.id)).toEqual([]);
}

async function askForLink(email = EMAIL) {
  const user = userEvent.setup();
  await user.type(screen.getByLabelText(t('signIn.email.label')), email);
  await user.click(screen.getByRole('button', { name: t('signIn.send') }));
  return user;
}

describe('the Sign in page', () => {
  it('renders from the generated fixtures on the mock transport', async () => {
    const { identity } = mockIdentity();
    renderSignIn(identity);
    expect(
      screen.getByRole('heading', { level: 1, name: t('signIn.title') })
    ).toBeInTheDocument();
    expect(screen.getByLabelText(t('signIn.email.label'))).toHaveAttribute(
      'autocomplete',
      'email'
    );
    await expectNoAxeViolations();
  });

  it('calls PortalIdentity.requestSignIn through the generated client and shows its answer', async () => {
    const { identity, transport } = mockIdentity();
    renderSignIn(identity);
    await askForLink(`  ${EMAIL} `);
    expect(
      await screen.findByText(t('signIn.check.title'))
    ).toBeInTheDocument();
    expect(
      screen.getByText(t('signIn.check.body', { email: EMAIL }))
    ).toBeInTheDocument();
    expect(screen.getByText(t('signIn.code.hint', { count: 8 }))).toBeVisible();
    expect(transport.calls).toEqual([
      {
        key: 'PortalIdentity.requestSignIn',
        input: { request: { email: EMAIL } },
      },
    ]);
    await expectNoAxeViolations();
  });

  it('calls PortalIdentity.exchangeCode through the generated client and signs in', async () => {
    const session = sample('PortalSessionInfo', { firstName: 'Ana' });
    const { identity, transport } = mockIdentity({
      handlers: { 'PortalIdentity.exchangeCode': () => session },
    });
    const { onSignedIn } = renderSignIn(identity);
    const user = await askForLink();
    await user.type(
      await screen.findByLabelText(t('signIn.code.label')),
      '12345678'
    );
    await user.click(screen.getByRole('button', { name: t('signIn.submit') }));
    await waitFor(() => expect(onSignedIn).toHaveBeenCalledWith(session));
    expect(transport.calls[1]).toEqual({
      key: 'PortalIdentity.exchangeCode',
      input: {
        exchange: { email: EMAIL, code: '12345678' },
        deviceLabel: 'Chrome on Windows',
      },
    });
  });

  it('calls PortalIdentity.exchangeLink once, even in StrictMode, and signs in', async () => {
    const session = sample('PortalSessionInfo', { firstName: 'Ana' });
    const { identity, transport } = mockIdentity({
      handlers: { 'PortalIdentity.exchangeLink': () => session },
    });
    const { onSignedIn } = renderSignIn(identity, { linkKey: LINK_KEY });
    expect(screen.getByRole('status')).toHaveTextContent(
      t('signIn.link.working')
    );
    await waitFor(() => expect(onSignedIn).toHaveBeenCalledWith(session));
    expect(transport.calls).toEqual([
      {
        key: 'PortalIdentity.exchangeLink',
        input: { linkKey: LINK_KEY, deviceLabel: 'Chrome on Windows' },
      },
    ]);
  });

  it('shows a known and an unknown email the same words and the same code box', async () => {
    const answers: string[] = [];
    for (const email of ['ana.ruiz@example.org', 'nobody.here@example.org']) {
      const { identity } = mockIdentity({
        handlers: {
          // The org may answer anything; the page never shows its messageKey.
          'PortalIdentity.requestSignIn': () =>
            sample('SignInAck', { codeLength: 8, messageKey: email }),
        },
      });
      const { container, unmount } = renderSignIn(identity);
      await askForLink(email);
      await screen.findByText(t('signIn.check.title'));
      answers.push(
        container.innerHTML
          .replaceAll(email, '{email}')
          .replace(/_r_\w+_/g, '{id}')
      );
      unmount();
    }
    expect(answers[0]).toBe(answers[1]);
  });

  it('asks for 8 numbers when the answer gives no usable code length', async () => {
    const { identity } = mockIdentity({
      handlers: {
        'PortalIdentity.requestSignIn': () =>
          sample('SignInAck', { codeLength: 0 }),
      },
    });
    renderSignIn(identity);
    await askForLink();
    expect(
      await screen.findByText(t('signIn.code.hint', { count: 8 }))
    ).toBeVisible();
  });

  it('asks for as many numbers as the answer says', async () => {
    const { identity } = mockIdentity({
      handlers: {
        'PortalIdentity.requestSignIn': () =>
          sample('SignInAck', { codeLength: 10 }),
      },
    });
    renderSignIn(identity);
    await askForLink();
    expect(
      await screen.findByText(t('signIn.code.hint', { count: 10 }))
    ).toBeVisible();
  });

  it('takes a pasted code with spaces and dashes', async () => {
    const session = sample('PortalSessionInfo', { firstName: 'Ana' });
    const { identity, transport } = mockIdentity({
      handlers: { 'PortalIdentity.exchangeCode': () => session },
    });
    const { onSignedIn } = renderSignIn(identity);
    const user = await askForLink();
    const box = await screen.findByLabelText(t('signIn.code.label'));
    expect(box).toHaveAttribute('autocomplete', 'one-time-code');
    expect(box).toHaveAttribute('inputmode', 'numeric');
    await user.click(box);
    await user.paste(' 1234-5678 ');
    await user.click(screen.getByRole('button', { name: t('signIn.submit') }));
    await waitFor(() => expect(onSignedIn).toHaveBeenCalledWith(session));
    expect(transport.calls[1]).toMatchObject({
      input: { exchange: { email: EMAIL, code: '12345678' } },
    });
  });

  it('sends one request when Send is pressed twice', async () => {
    let finish: (() => void) | undefined;
    const requestSignIn = vi.fn(
      () =>
        new Promise<ReturnType<typeof sample<'SignInAck'>>>(resolve => {
          finish = () => resolve(sample('SignInAck', { codeLength: 8 }));
        })
    );
    const { identity } = mockIdentity();
    renderSignIn({ ...identity, requestSignIn } as unknown as SignInOperations);
    const user = userEvent.setup();
    await user.type(screen.getByLabelText(t('signIn.email.label')), EMAIL);
    const send = screen.getByRole('button', { name: t('signIn.send') });
    await user.click(send);
    await user.click(send);
    finish?.();
    expect(await screen.findByText(t('signIn.check.title'))).toBeVisible();
    expect(requestSignIn).toHaveBeenCalledTimes(1);
  });

  it('checks the email on the step before calling the service', async () => {
    const { identity, transport } = mockIdentity();
    renderSignIn(identity);
    await askForLink('not-an-email');
    expect(screen.getByText(t('signIn.email.invalid'))).toBeVisible();
    expect(screen.getByLabelText(t('signIn.email.label'))).toHaveAttribute(
      'aria-invalid',
      'true'
    );
    expect(transport.calls).toEqual([]);
  });

  it('checks the code length and digits before calling the service', async () => {
    const { identity, transport } = mockIdentity();
    renderSignIn(identity);
    const user = await askForLink();
    await user.type(
      await screen.findByLabelText(t('signIn.code.label')),
      '12a'
    );
    await user.click(screen.getByRole('button', { name: t('signIn.submit') }));
    expect(
      screen.getByText(t('signIn.code.invalid', { count: 8 }))
    ).toBeVisible();
    expect(transport.calls).toHaveLength(1);
  });

  it.each([
    ['PW_Error_Rate_Limited', 'shared.error.rateLimited'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows the %s message in plain words on the email step',
    async (labelKey, messageKey) => {
      const { identity } = mockIdentity({
        handlers: {
          'PortalIdentity.requestSignIn': () => {
            throw new PwApiError(labelKey, 'PortalIdentity.requestSignIn');
          },
        },
      });
      renderSignIn(identity);
      await askForLink();
      expect(await screen.findByRole('alert')).toHaveTextContent(t(messageKey));
      expect(screen.getByLabelText(t('signIn.email.label'))).toHaveValue(EMAIL);
    }
  );

  it.each([
    ['PW_Error_Idn_Code_Wrong', 'portalIdentity.error.codeWrong'],
    ['PW_Error_Idn_Link_Expired', 'portalIdentity.error.linkExpired'],
    ['PW_Error_Rate_Limited', 'shared.error.rateLimited'],
    ['PW_Error_Validation', 'shared.error.validation'],
  ] as const)(
    'shows the %s message in plain words on the code step',
    async (labelKey, messageKey) => {
      const { identity } = mockIdentity({
        failures: { 'PortalIdentity.exchangeCode': labelKey },
      });
      const { onSignedIn } = renderSignIn(identity);
      const user = await askForLink();
      await user.type(
        await screen.findByLabelText(t('signIn.code.label')),
        '87654321'
      );
      await user.click(
        screen.getByRole('button', { name: t('signIn.submit') })
      );
      expect(await screen.findByRole('alert')).toHaveTextContent(t(messageKey));
      expect(screen.getByLabelText(t('signIn.code.label'))).toHaveValue(
        '87654321'
      );
      expect(onSignedIn).not.toHaveBeenCalled();
    }
  );

  it('shows the PW_Error_Idn_Link_Expired message and the email box when a link is old', async () => {
    const { identity } = mockIdentity({
      failures: { 'PortalIdentity.exchangeLink': 'PW_Error_Idn_Link_Expired' },
    });
    renderSignIn(identity, { linkKey: LINK_KEY });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      t('portalIdentity.error.linkExpired')
    );
    expect(screen.getByLabelText(t('signIn.email.label'))).toBeVisible();
  });

  it('shows "something went wrong" for an error with no label', async () => {
    const identity: SignInOperations = {
      requestSignIn: () => Promise.reject(new Error('offline')),
      exchangeLink: () => Promise.reject(new Error('offline')),
      exchangeCode: () => Promise.reject(new Error('offline')),
    };
    renderSignIn(identity);
    await askForLink();
    expect(await screen.findByRole('alert')).toHaveTextContent(
      t('shared.error.unexpected')
    );
  });

  it('sends a new code and goes back to change the email', async () => {
    const { identity, transport } = mockIdentity();
    renderSignIn(identity);
    const user = await askForLink();
    await user.click(
      await screen.findByRole('button', { name: t('signIn.resend') })
    );
    expect(await screen.findByText(t('signIn.resent'))).toBeVisible();
    expect(transport.calls.map(c => c.key)).toEqual([
      'PortalIdentity.requestSignIn',
      'PortalIdentity.requestSignIn',
    ]);
    await user.click(
      screen.getByRole('button', { name: t('signIn.changeEmail') })
    );
    expect(screen.getByLabelText(t('signIn.email.label'))).toHaveValue(EMAIL);
  });

  it('works by keyboard alone', async () => {
    const { identity } = mockIdentity();
    renderSignIn(identity);
    const user = userEvent.setup();
    await user.tab();
    expect(screen.getByLabelText(t('signIn.email.label'))).toHaveFocus();
    await user.keyboard(`${EMAIL}{Enter}`);
    expect(await screen.findByText(t('signIn.check.title'))).toBeVisible();
    await user.tab();
    expect(screen.getByLabelText(t('signIn.code.label'))).toHaveFocus();
    await user.tab();
    expect(
      screen.getByRole('button', { name: t('signIn.submit') })
    ).toHaveFocus();
  });
});

describe('the Sign in page as a guest', () => {
  it('sends no session field on the public sign-in operations', async () => {
    const bodies: Record<string, unknown>[] = [];
    const fetch = vi.fn(async (_url: RequestInfo | URL, init?: RequestInit) => {
      bodies.push(JSON.parse(String(init?.body)) as Record<string, unknown>);
      const answer =
        bodies.length === 1
          ? sample('SignInAck', { codeLength: 8 })
          : sample('PortalSessionInfo');
      return new Response(JSON.stringify(answer), { status: 200 });
    });
    const transport = createFetchTransport({
      apiPath: '/volunteer',
      fetch,
      // A stale key in the tab must still never go out on a public call.
      session: () => 'stale-session-key',
    });
    const { onSignedIn } = renderSignIn(
      createPortalClient(transport).portalIdentity
    );
    const user = await askForLink();
    await user.type(
      await screen.findByLabelText(t('signIn.code.label')),
      '12345678'
    );
    await user.click(screen.getByRole('button', { name: t('signIn.submit') }));
    await waitFor(() => expect(onSignedIn).toHaveBeenCalled());
    expect(bodies).toHaveLength(2);
    for (const body of bodies) expect(body).not.toHaveProperty('session');
    for (const [url] of fetch.mock.calls) {
      expect(String(url)).not.toMatch(/[?#]/);
      expect(String(url)).not.toContain('12345678');
    }
  });

  it('posts the link key in the body only, never in the address', async () => {
    const urls: string[] = [];
    const bodies: string[] = [];
    const transport = createFetchTransport({
      apiPath: '/volunteer',
      fetch: async (url, init) => {
        urls.push(String(url));
        bodies.push(String(init?.body));
        return new Response(JSON.stringify(sample('PortalSessionInfo')), {
          status: 200,
        });
      },
    });
    const log = vi.spyOn(console, 'log');
    const { onSignedIn } = renderSignIn(
      createPortalClient(transport).portalIdentity,
      { linkKey: LINK_KEY }
    );
    await waitFor(() => expect(onSignedIn).toHaveBeenCalled());
    expect(urls).toEqual([
      '/volunteer/services/apexrest/portwood/v1/portal-identity/exchangeLink',
    ]);
    expect(JSON.parse(bodies[0] ?? '{}')).toMatchObject({ linkKey: LINK_KEY });
    expect(JSON.stringify(log.mock.calls)).not.toContain(LINK_KEY);
    log.mockRestore();
  });
});

describe('reading the link from the address', () => {
  function addressBar(pathname: string, hash: string, search = ''): AddressBar {
    return {
      location: { pathname, hash, search },
      history: { replaceState: vi.fn() },
    };
  }

  it('takes the key from after # and replaces the address, so Back cannot bring it back', () => {
    const bar = addressBar(
      '/volunteer/sign-in',
      `#link=${LINK_KEY}`,
      '?lang=es'
    );
    expect(takeLinkKey(bar)).toBe(LINK_KEY);
    expect(bar.history.replaceState).toHaveBeenCalledWith(
      null,
      '',
      '/volunteer?lang=es#/sign-in'
    );
  });

  it('lands on the site root when the link has no path', () => {
    const bar = addressBar('/sign-in', `#link=${LINK_KEY}`);
    expect(takeLinkKey(bar)).toBe(LINK_KEY);
    expect(bar.history.replaceState).toHaveBeenCalledWith(
      null,
      '',
      '/#/sign-in'
    );
  });

  it('keeps any other path as it is', () => {
    const bar = addressBar('/volunteer/', `#link=${LINK_KEY}`);
    takeLinkKey(bar);
    expect(bar.history.replaceState).toHaveBeenCalledWith(
      null,
      '',
      '/volunteer/#/sign-in'
    );
  });

  it.each([
    ['a portal route', '#/shifts'],
    ['no hash', ''],
    ['a key too long', `#link=${'a'.repeat(65)}`],
    ['a key with odd characters', '#link=abc<script>'],
    ['a key in the wrong place', `#/sign-in?link=${LINK_KEY}`],
  ])('leaves the address alone for %s', (_name, hash) => {
    const bar = addressBar('/volunteer/', hash);
    expect(takeLinkKey(bar)).toBeNull();
    expect(bar.history.replaceState).not.toHaveBeenCalled();
  });

  it('reads the real window by default', () => {
    window.history.replaceState(null, '', `/sign-in#link=${LINK_KEY}`);
    expect(takeLinkKey()).toBe(LINK_KEY);
    expect(window.location.hash).toBe('#/sign-in');
    expect(window.location.href).not.toContain(LINK_KEY);
  });
});

describe('the device name', () => {
  it.each([
    [CHROME_ON_WINDOWS, 'Chrome on Windows'],
    [
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
      'Safari on iOS',
    ],
    [
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 14.0; rv:120.0) Gecko/20100101 Firefox/120.0',
      'Firefox on Mac',
    ],
    ['curl/8.0', 'A web browser'],
    ['', 'A web browser'],
  ])('names %s', (userAgent, name) => {
    expect(describeDevice(userAgent, t)).toBe(name);
  });
});
