import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { sample } from '@/api/mocks';
import { TEST_PAGES, renderPortal } from '../../test/portal';
import { route } from './route';

const SHIFT = sample('OpenShiftView', {
  shiftId: 'a0PPW0000000000001',
  roleName: 'Saturday Food Sort',
});
const SIGN_IN = TEST_PAGES.filter(page => page.path === 'sign-in');
const PAGES = [route, ...SIGN_IN];
const listed = { 'ShiftGeneration.listOpenShifts': () => [SHIFT] };

describe('the Sign up for a shift route', () => {
  it('is a signed-in page at #/shifts in the menu', () => {
    expect(route).toMatchObject({
      path: 'shifts',
      access: 'signedIn',
      menu: { labelKey: 'signUp.menu', icon: 'calendar' },
    });
  });

  it('lists open shifts with the portal client and the tab session', async () => {
    const { transport } = renderPortal({
      at: '/shifts',
      signedInAs: 'ava-key',
      pages: PAGES,
      handlers: listed,
    });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Sign up for a shift',
      })
    ).toBeInTheDocument();
    expect(
      await screen.findByRole('button', { name: SHIFT.roleName })
    ).toBeInTheDocument();
    expect(transport.calls.map(call => call.key)).toContain(
      'ShiftGeneration.listOpenShifts'
    );
    const menu = screen.getByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /Sign up for a shift/ })
    ).toHaveAttribute('href', '/shifts');
  });

  it('sends a signed-out person to Sign in without asking for shifts', async () => {
    const { router, transport } = renderPortal({ at: '/shifts', pages: PAGES });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(transport.calls.map(call => call.key)).not.toContain(
      'ShiftGeneration.listOpenShifts'
    );
  });

  it('forgets an expired session and goes to Sign in', async () => {
    const { router, session } = renderPortal({
      at: '/shifts',
      signedInAs: 'ava-key',
      pages: PAGES,
      failures: { 'ShiftGeneration.listOpenShifts': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });

  it('opens a shift from the list inside the portal', async () => {
    const user = userEvent.setup();
    renderPortal({
      at: '/shifts',
      signedInAs: 'ava-key',
      pages: PAGES,
      handlers: listed,
    });
    await user.click(
      await screen.findByRole('button', { name: SHIFT.roleName })
    );
    expect(
      await screen.findByRole('button', { name: 'Back to all shifts' })
    ).toBeInTheDocument();
    await waitFor(() =>
      expect(
        screen.getByRole('heading', { level: 1, name: SHIFT.roleName })
      ).toHaveFocus()
    );
  });
});
