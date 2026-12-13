import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { OPERATIONS } from '@/api/generated';
import { renderPortal } from './test/portal';
import { routes } from './routes';

const signedInCalls = (calls: { key: string }[]) =>
  calls.filter(
    call =>
      call.key !== 'PortalIdentity.whoAmI' &&
      OPERATIONS[call.key as keyof typeof OPERATIONS].audience === 'portal'
  );

describe('the portal routes', () => {
  it('shows the home page at /', async () => {
    renderPortal();
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Find a way to help',
      })
    ).toBeInTheDocument();
  });

  it('opens a public page for anyone', async () => {
    renderPortal({ at: '/opportunities' });
    expect(await screen.findByText('Opportunities page')).toBeInTheDocument();
  });

  it('sends a signed-out person from a signed-in page to Sign in', async () => {
    const { router, transport } = renderPortal({ at: '/my-commitments' });
    expect(await screen.findByText('Sign in page')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe('/sign-in');
    expect(screen.queryByText('My commitments page')).toBeNull();
    expect(signedInCalls(transport.calls)).toEqual([]);
    expect(transport.calls.map(call => call.key)).not.toContain(
      'PortalIdentity.whoAmI'
    );
  });

  it('waits for who am I before opening a signed-in page', async () => {
    renderPortal({
      at: '/my-commitments',
      signedInAs: 'ava-key',
      latencyMs: 20,
    });
    expect(await screen.findByRole('status')).toHaveTextContent(
      'Getting your page ready…'
    );
    expect(await screen.findByText('My commitments page')).toBeInTheDocument();
  });

  it('keeps lead tools from a volunteer who is not a lead', async () => {
    renderPortal({ at: '/lead-tools', signedInAs: 'ava-key' });
    expect(
      await screen.findByRole('heading', { name: "We can't find that page" })
    ).toBeInTheDocument();
    expect(screen.queryByText('Lead tools page')).toBeNull();
  });

  it('shows not found for an unknown page', async () => {
    renderPortal({ at: '/nowhere' });
    expect(
      await screen.findByRole('heading', { name: "We can't find that page" })
    ).toBeInTheDocument();
  });

  it('builds the app routes from the page folders, inside the layout', () => {
    expect(routes).toHaveLength(1);
    expect(routes[0]?.path).toBe('/');
    const children = routes[0]?.children ?? [];
    expect(children[0]).toMatchObject({ index: true });
    expect(children.at(-1)).toMatchObject({ path: '*' });
  });
});
