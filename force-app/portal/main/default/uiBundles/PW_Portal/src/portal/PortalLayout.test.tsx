import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { OPERATIONS } from '@/api/generated';
import { expectNoAxeViolations } from '../test/axe';
import { AVA, renderPortal, TEST_PAGES } from '../test/portal';
import { applyBranding, siteLogo, textOn } from './PortalLayout';

afterEach(() => {
  document.documentElement.removeAttribute('style');
});

const portalCalls = (calls: { key: string }[]) =>
  calls.filter(
    call =>
      OPERATIONS[call.key as keyof typeof OPERATIONS].audience === 'portal'
  );

describe('the portal header', () => {
  it('shows the org name, logo, and colors', async () => {
    const { transport } = renderPortal();
    const home = await screen.findByRole('link', {
      name: 'Riverside Helpers home',
    });
    expect(within(home).getByText('Riverside Helpers')).toBeInTheDocument();
    expect(home.querySelector('img')).toHaveAttribute(
      'src',
      '/volunteer/sfsites/c/riverside-logo.png'
    );
    expect(
      document.documentElement.style.getPropertyValue('--pw-color-brand-accent')
    ).toBe('#1B5FAA');
    expect(transport.calls).toEqual([
      { key: 'Setup.getPortalBranding', input: {} },
    ]);
  });

  it('shows the product name until branding arrives, and when it fails', async () => {
    renderPortal({
      failures: { 'Setup.getPortalBranding': 'PW_Error_Unexpected' },
    });
    expect(
      await screen.findByRole('link', { name: 'Portwood Workforce home' })
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(
        document.documentElement.style.getPropertyValue(
          '--pw-color-brand-accent'
        )
      ).toBe('')
    );
  });

  it('greets a signed-in volunteer and offers Sign out', async () => {
    const { transport } = renderPortal({ signedInAs: 'ava-key' });
    expect(await screen.findByText('Hi, Ava')).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Sign out' })
    ).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Sign in' })).toBeNull();
    expect(transport.calls.map(call => call.key)).toContain(
      'PortalIdentity.whoAmI'
    );
  });

  it('signs out on the org, forgets the session, and goes home', async () => {
    const user = userEvent.setup();
    const { session, transport, router } = renderPortal({
      signedInAs: 'ava-key',
      at: '/my-commitments',
    });
    await user.click(await screen.findByRole('button', { name: 'Sign out' }));
    await waitFor(() => expect(session.get()).toBeNull());
    expect(transport.calls.map(call => call.key)).toContain(
      'PortalIdentity.signOut'
    );
    expect(router.state.location.pathname).toBe('/');
    expect(
      await screen.findByRole('link', { name: 'Sign in' })
    ).toBeInTheDocument();
  });

  it('still signs out in this tab when the org cannot be reached', async () => {
    const user = userEvent.setup();
    const { session } = renderPortal({
      signedInAs: 'ava-key',
      failures: { 'PortalIdentity.signOut': 'PW_Error_Unexpected' },
    });
    await user.click(await screen.findByRole('button', { name: 'Sign out' }));
    await waitFor(() => expect(session.get()).toBeNull());
  });

  it('clears a refused session and says why in plain words', async () => {
    const { session } = renderPortal({
      signedInAs: 'revoked-key',
      failures: { 'PortalIdentity.whoAmI': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      "You can't do that. Sign in again, or ask a coordinator for access."
    );
    expect(session.get()).toBeNull();
    expect(screen.getByRole('link', { name: 'Sign in' })).toBeInTheDocument();
  });

  it('shows a plain message for an error with no label of its own', async () => {
    renderPortal({
      signedInAs: 'ava-key',
      failures: { 'PortalIdentity.whoAmI': 'PW_Error_Made_Up' },
    });
    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Something went wrong. Please try again.'
    );
  });
});

describe('the portal menu', () => {
  it('lists only public pages for a signed-out person', async () => {
    const { transport } = renderPortal();
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    const entries = within(menu)
      .getAllByRole('link')
      .map(link => link.textContent);
    expect(entries).toEqual(['Home', 'Program', 'Sign in']);
    expect(portalCalls(transport.calls)).toEqual([]);
  });

  it('leaves out Sign in when this build has no Sign in page', async () => {
    renderPortal({
      pages: TEST_PAGES.filter(page => page.path !== 'sign-in'),
    });
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu)
        .getAllByRole('link')
        .map(link => link.textContent)
    ).toEqual(['Home', 'Program']);
  });

  it('adds signed-in pages for a volunteer, but no lead tools', async () => {
    renderPortal({ signedInAs: 'ava-key' });
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    await within(menu).findByRole('link', { name: 'Job' });
    expect(within(menu).queryByRole('link', { name: 'Repeat' })).toBeNull();
  });

  it('adds the lead tools for a lead volunteer', async () => {
    renderPortal({
      signedInAs: 'leo-key',
      handlers: { 'PortalIdentity.whoAmI': () => ({ ...AVA, lead: true }) },
    });
    const menu = await screen.findByRole('navigation', { name: 'Portal menu' });
    expect(
      await within(menu).findByRole('link', { name: 'Repeat' })
    ).toBeInTheDocument();
  });

  it('opens and closes on a small screen, and closes on a new page', async () => {
    const user = userEvent.setup();
    renderPortal();
    const toggle = await screen.findByRole('button', { name: 'Menu' });
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    await user.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    await user.click(screen.getByRole('link', { name: 'Program' }));
    expect(await screen.findByText('Opportunities page')).toBeInTheDocument();
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
  });

  it('works by keyboard from a skip link, with no axe problems', async () => {
    const user = userEvent.setup();
    renderPortal();
    await screen.findByRole('link', { name: 'Riverside Helpers home' });
    await user.tab();
    const skip = screen.getByRole('link', { name: 'Skip to main content' });
    expect(skip).toHaveFocus();
    expect(skip).toHaveAttribute('href', '#pw-main');
    expect(document.getElementById('pw-main')).toBeInTheDocument();
    await expectNoAxeViolations();
  });
});

describe('branding helpers', () => {
  it('sets a readable text color on the brand color', () => {
    const root = document.createElement('div');
    applyBranding({ primaryColor: '#FFE000' }, root);
    expect(root.style.getPropertyValue('--pw-color-brand-on-accent')).toBe(
      '#000000'
    );
    expect(textOn('#1B5FAA')).toBe('#FFFFFF');
  });

  it('ignores a value that is not a #RRGGBB color', () => {
    const root = document.createElement('div');
    for (const primaryColor of ['red', 'url(x)', '#12345', '']) {
      applyBranding({ primaryColor }, root);
    }
    expect(root.getAttribute('style')).toBeNull();
  });

  it('loads a logo only from the site itself', () => {
    expect(siteLogo('/volunteer/sfsites/c/logo.png')).toBe(
      '/volunteer/sfsites/c/logo.png'
    );
    expect(siteLogo('https://example.org/logo.png')).toBeNull();
    expect(siteLogo('//example.org/logo.png')).toBeNull();
    expect(siteLogo('javascript:alert(1)')).toBeNull();
    expect(siteLogo(null)).toBeNull();
  });
});
