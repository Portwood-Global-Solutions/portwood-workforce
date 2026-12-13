import { render } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { createMockTransport, type MockTransportOptions } from '@/api/mocks';
import type { OutputOf } from '@/api/generated';
import { PortalProviders } from '../App';
import type { PortalPageRoute } from '../portal/navigation';
import { createTabSessionStore } from '../portal/session';
import { buildRoutes } from '../routes';

/** A session store on a plain map, so a test never touches the tab's storage. */
export function memorySessionStore(session: string | null = null) {
  const values = new Map<string, string>();
  const store = createTabSessionStore({
    getItem: key => values.get(key) ?? null,
    setItem: (key, value) => void values.set(key, value),
    removeItem: key => void values.delete(key),
  });
  if (session) store.set(session);
  return store;
}

export const RIVERSIDE: OutputOf<'Setup.getPortalBranding'> = {
  organizationName: 'Riverside Helpers',
  logoUrl: '/volunteer/sfsites/c/riverside-logo.png',
  primaryColor: '#1B5FAA',
  accentColor: '#1B5FAA',
  giveEnabled: false,
};

export const AVA: OutputOf<'PortalIdentity.whoAmI'> = {
  firstName: 'Ava',
  lastName: 'Reed',
  email: 'ava.reed@example.org',
  lead: false,
  groupLeader: false,
  householdManager: false,
  preferredLanguage: 'en_US',
  minor: false,
};

/**
 * Pages like the ones the page cards add: public, signed-in, and lead. Their
 * menu words borrow catalog keys: Program (public), Job (signed in), and
 * Repeat (lead).
 */
export const TEST_PAGES: PortalPageRoute[] = [
  {
    path: 'opportunities',
    access: 'public',
    element: <p>Opportunities page</p>,
    menu: {
      labelKey: 'common.demo.shift.program.name',
      icon: 'calendar',
      order: 10,
    },
  },
  {
    path: 'sign-in',
    access: 'public',
    element: <p>Sign in page</p>,
  },
  {
    path: 'my-commitments',
    element: <p>My commitments page</p>,
    menu: { labelKey: 'common.demo.shift.role.name', icon: 'clock', order: 20 },
  },
  {
    path: 'lead-tools',
    access: 'lead',
    element: <p>Lead tools page</p>,
    menu: {
      labelKey: 'common.demo.shift.repeat.name',
      icon: 'people',
      order: 30,
    },
  },
];

export interface RenderPortalOptions extends MockTransportOptions {
  at?: string;
  signedInAs?: string | null;
  pages?: PortalPageRoute[];
}

/** Renders the portal shell on the mock transport. */
export function renderPortal({
  at = '/',
  signedInAs = null,
  pages = TEST_PAGES,
  ...transportOptions
}: RenderPortalOptions = {}) {
  const session = memorySessionStore(signedInAs);
  const transport = createMockTransport({
    session: session.get,
    ...transportOptions,
    handlers: {
      'Setup.getPortalBranding': () => structuredClone(RIVERSIDE),
      'PortalIdentity.whoAmI': () => structuredClone(AVA),
      ...transportOptions.handlers,
    },
  });
  const router = createMemoryRouter(buildRoutes(pages), {
    initialEntries: [at],
  });
  const view = render(
    <PortalProviders locale="en" transport={transport} session={session}>
      <RouterProvider router={router} />
    </PortalProviders>
  );
  return { ...view, router, session, transport };
}
