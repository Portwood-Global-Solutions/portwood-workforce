import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { sample } from '@/api/mocks';
import { TEST_PAGES, renderPortal } from '../../test/portal';
import { route } from './route';

const OFFER = sample('SwapOffer', { claimedByName: null });
const SIGN_IN = TEST_PAGES.filter(page => page.path === 'sign-in');
const PAGES = [route, ...SIGN_IN];
const listed = { 'Swaps.listSwapOffers': () => [structuredClone(OFFER)] };

describe('the Swap a shift route', () => {
  it('is a signed-in page at #/swaps in the menu', () => {
    expect(route).toMatchObject({
      path: 'swaps',
      access: 'signedIn',
      menu: { labelKey: 'swaps.portal.menu', icon: 'repeat' },
    });
  });

  it('lists offers with the portal client and the tab session', async () => {
    const { transport } = renderPortal({
      at: '/swaps',
      signedInAs: 'ava-key',
      pages: PAGES,
      handlers: listed,
    });
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Swap a shift' })
    ).toBeInTheDocument();
    expect(await screen.findByText(OFFER.shiftName)).toBeInTheDocument();
    expect(transport.calls.map(call => call.key)).toContain(
      'Swaps.listSwapOffers'
    );
    const menu = screen.getByRole('navigation', { name: 'Portal menu' });
    expect(
      within(menu).getByRole('link', { name: /Swap a shift/ })
    ).toHaveAttribute('href', '/swaps');
  });

  it('offers the booking named in ?offer= from My schedule', async () => {
    const user = userEvent.setup();
    const { transport } = renderPortal({
      at: `/swaps?offer=${OFFER.assignmentId}`,
      signedInAs: 'ava-key',
      pages: PAGES,
      handlers: listed,
    });
    await user.click(
      await screen.findByRole('button', { name: 'Offer this shift' })
    );
    await screen.findByText(
      "Your shift is on offer. We'll tell you when someone takes it."
    );
    const offered = transport.calls.find(
      call => call.key === 'Swaps.offerMyShift'
    );
    expect(offered?.input).toMatchObject({
      assignmentId: OFFER.assignmentId,
    });
  });

  it('sends a signed-out person to Sign in without asking for offers', async () => {
    const { router, transport } = renderPortal({ at: '/swaps', pages: PAGES });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(transport.calls.map(call => call.key)).not.toContain(
      'Swaps.listSwapOffers'
    );
  });

  it('forgets an expired session and goes to Sign in', async () => {
    const { router, session } = renderPortal({
      at: '/swaps',
      signedInAs: 'ava-key',
      pages: PAGES,
      failures: { 'Swaps.listSwapOffers': 'PW_Error_Not_Authorized' },
    });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(session.get()).toBeNull();
  });
});
