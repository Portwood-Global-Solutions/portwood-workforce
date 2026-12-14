import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { en } from '@/i18n/generated/catalog';
import { expectNoAxeViolations } from '../../test/axe';
import { renderPortal, TEST_PAGES } from '../../test/portal';
import { route as myProfileRoute } from '../my-profile/route';
import {
  clearConfirmation,
  confirmOnce,
  takeConfirmKey,
  type EmailChangeAck,
} from './confirmEmail';
import { route } from './route';

const KEY = 'k'.repeat(43);
const PAGES = [...TEST_PAGES, route, myProfileRoute];

function addressBar(pathname: string, hash: string) {
  const location = { hash, pathname, search: '' };
  const replaceState = vi.fn((_: unknown, __: string, url: string) => {
    location.hash = url.slice(url.indexOf('#'));
  });
  return { location, history: { replaceState } };
}

/** Opens the page as an emailed link would: the key arrives in the hash. */
function openLink(
  answer: (input: { linkKey: string }) => EmailChangeAck,
  options: { failures?: Record<string, string>; signedInAs?: string } = {}
) {
  takeConfirmKey(addressBar('/volunteer/confirm-email', `#link=${KEY}`));
  return renderPortal({
    at: '/confirm-email',
    pages: PAGES,
    signedInAs: options.signedInAs ?? null,
    failures: options.failures as never,
    handlers: { 'PortalIdentity.confirmEmailChange': answer },
  });
}

/** The page's own blue Sign in button, apart from the one in the portal header. */
const signInButton = () =>
  screen
    .queryAllByRole('link', { name: en['portal.shell.signIn'] })
    .find(link => link.getAttribute('data-pw-action') === 'go');

const confirmCalls = (transport: {
  calls: { key: string; input: unknown }[];
}) =>
  transport.calls.filter(
    call => call.key === 'PortalIdentity.confirmEmailChange'
  );

afterEach(() => clearConfirmation());

describe('Confirm email (IDN-008)', () => {
  it('opens like every page: eyebrow, title, one-line intro, and the three steps of a new email', async () => {
    openLink(() => ({ messageKey: 'myProfile.email.checkNew' }));
    expect(screen.getByText(en['confirmEmail.eyebrow'])).toBeInTheDocument();
    expect(screen.getByText(en['confirmEmail.intro'])).toBeInTheDocument();
    const how = screen.getByRole('region', {
      name: en['confirmEmail.howItWorks.title'],
    });
    expect(
      within(how)
        .getAllByRole('listitem')
        .map(item => item.textContent)
    ).toEqual([
      en['confirmEmail.howItWorks.step1'],
      en['confirmEmail.howItWorks.step2'],
      en['confirmEmail.howItWorks.step3'],
    ]);
    await screen.findByText(en['myProfile.email.checkNew']);
  });

  it.each([
    [
      'checkNew',
      () => ({ messageKey: 'myProfile.email.checkNew' }),
      undefined,
      0,
    ],
    [
      'changed',
      () => ({ messageKey: 'myProfile.email.changed' }),
      undefined,
      1,
    ],
    [
      'failed',
      () => ({ messageKey: '' }),
      { 'PortalIdentity.confirmEmailChange': 'PW_Error_Idn_Link_Expired' },
      0,
    ],
  ] as const)(
    'shows at most one blue button when the link is %s',
    async (_, answer, failures, blue) => {
      const { container } = openLink(answer, { failures });
      await screen.findByText(
        failures
          ? en['confirmEmail.failed']
          : en[answer().messageKey as keyof typeof en]
      );
      expect(
        container.querySelectorAll('main [data-pw-action="go"]')
      ).toHaveLength(blue);
    }
  );

  it('sends the key in the body once and asks to check the new email after the current one said yes', async () => {
    const { transport, container } = openLink(() => ({
      messageKey: 'myProfile.email.checkNew',
    }));
    expect(
      screen.getByRole('heading', { level: 1, name: en['confirmEmail.title'] })
    ).toBeInTheDocument();
    expect(
      await screen.findByText(en['myProfile.email.checkNew'])
    ).toBeInTheDocument();
    expect(confirmCalls(transport)).toEqual([
      { key: 'PortalIdentity.confirmEmailChange', input: { linkKey: KEY } },
    ]);
    expect(signInButton()).toBeUndefined();
    await expectNoAxeViolations(container);
  });

  it('says the email changed, ends this tab’s sign-in, and offers Sign in', async () => {
    const user = userEvent.setup();
    const { session } = openLink(
      () => ({ messageKey: 'myProfile.email.changed' }),
      { signedInAs: 'ana-key' }
    );
    expect(
      await screen.findByText(en['myProfile.email.changed'])
    ).toBeInTheDocument();
    expect(session.get()).toBeNull();
    await user.click(signInButton() as HTMLElement);
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
  });

  it('gives every link that does not work the same words and a way back to My profile', async () => {
    const { container } = openLink(() => ({ messageKey: '' }), {
      failures: {
        'PortalIdentity.confirmEmailChange': 'PW_Error_Idn_Link_Expired',
      },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['confirmEmail.failed']
    );
    expect(
      screen.getByRole('link', { name: en['confirmEmail.toProfile'] })
    ).toHaveAttribute('href', expect.stringContaining('profile'));
    await expectNoAxeViolations(container);
  });

  it('says to wait when there were too many tries', async () => {
    openLink(() => ({ messageKey: '' }), {
      failures: {
        'PortalIdentity.confirmEmailChange': 'PW_Error_Rate_Limited',
      },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['shared.error.rateLimited']
    );
  });

  it('calls nothing when opened without a key', async () => {
    const { transport } = renderPortal({ at: '/confirm-email', pages: PAGES });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      en['confirmEmail.failed']
    );
    expect(confirmCalls(transport)).toEqual([]);
  });

  it('shows Checking while the link is checked', async () => {
    takeConfirmKey(addressBar('/volunteer/confirm-email', `#link=${KEY}`));
    renderPortal({
      at: '/confirm-email',
      pages: PAGES,
      latencyMs: 50,
      handlers: {
        'PortalIdentity.confirmEmailChange': () => ({
          messageKey: 'myProfile.email.checkNew',
        }),
      },
    });
    expect(screen.getByRole('status')).toHaveTextContent(
      en['confirmEmail.checking']
    );
    await waitFor(() =>
      expect(screen.getByRole('status')).toHaveTextContent(
        en['myProfile.email.checkNew']
      )
    );
  });
});

describe('takeConfirmKey', () => {
  it('takes the key from a confirm-email link and removes it from the address bar', async () => {
    const bar = addressBar('/volunteer/confirm-email', `#link=${KEY}`);
    takeConfirmKey(bar);
    expect(bar.history.replaceState).toHaveBeenCalledWith(
      null,
      '',
      '/volunteer/confirm-email#/confirm-email'
    );
    expect(bar.location.hash).not.toContain(KEY);
    const confirm = vi.fn(async () => ({
      messageKey: 'myProfile.email.checkNew',
    }));
    const first = confirmOnce(confirm);
    expect(confirmOnce(confirm)).toBe(first);
    expect(confirm).toHaveBeenCalledTimes(1);
    expect(confirm).toHaveBeenCalledWith(KEY);
    await first;
  });

  it('leaves a sign-in link for Sign in', () => {
    const bar = addressBar('/volunteer/sign-in', `#link=${KEY}`);
    takeConfirmKey(bar);
    expect(bar.history.replaceState).not.toHaveBeenCalled();
    expect(confirmOnce(vi.fn())).toBeNull();
  });

  it('removes an empty key from the address bar and sends nothing', () => {
    const bar = addressBar('/volunteer/confirm-email/', '#link=');
    takeConfirmKey(bar);
    expect(bar.location.hash).toBe('#/confirm-email');
    const confirm = vi.fn();
    expect(confirmOnce(confirm)).toBeNull();
    expect(confirm).not.toHaveBeenCalled();
  });

  it('takes the key as the portal loads, before Sign in looks for its own link', async () => {
    window.history.replaceState(
      null,
      '',
      `/volunteer/confirm-email#link=${KEY}`
    );
    try {
      vi.resetModules();
      const session = await import('@/portal/session');
      await import('../../routes');
      expect(window.location.hash).toBe('#/confirm-email');
      expect(session.takeLinkKey()).toBeNull();
    } finally {
      window.history.replaceState(null, '', '/');
    }
  });
});
