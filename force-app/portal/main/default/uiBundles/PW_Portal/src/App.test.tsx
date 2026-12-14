import { existsSync, lstatSync, realpathSync } from 'node:fs';
import { resolve } from 'node:path';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { describe, expect, it } from 'vitest';
import { createMockTransport } from '@/api/mocks';
import { createTranslator, defaultCatalog, type Locale } from '@/i18n';
import { en as portalEn, es as portalEs } from '@/i18n/generated/catalog';
import * as kit from '@/ui';
import * as wizard from '@/wizard';
import { expectNoAxeViolations } from './test/axe';
import {
  App,
  pickRoutes,
  PortalIsOnPage,
  PortalProviders,
  SCAFFOLD_ROUTES,
  usePortalClient,
} from './App';

function renderAt(route: string, locale: Locale = 'en') {
  const transport = createMockTransport({ session: () => null });
  const router = createMemoryRouter(SCAFFOLD_ROUTES, {
    initialEntries: [route],
  });
  render(
    <PortalProviders locale={locale} transport={transport} strictMessages>
      <RouterProvider router={router} />
    </PortalProviders>
  );
  return { router, transport };
}

describe('the portal scaffold', () => {
  it("shows the 'portal is on' page at / on the mock transport", async () => {
    const { transport } = renderAt('/');
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'The volunteer portal is on',
      })
    ).toBeInTheDocument();
    expect(
      screen.getByText('Pages for volunteers will show here soon.')
    ).toBeInTheDocument();
    expect(transport.calls).toEqual([]);
    await expectNoAxeViolations();
  });

  it('shows the not-found text for an unknown hash route, and links home', async () => {
    const user = userEvent.setup();
    const { router } = renderAt('/no-such-page');
    expect(
      await screen.findByRole('heading', { name: "We can't find that page" })
    ).toBeInTheDocument();
    await expectNoAxeViolations();
    const home = screen.getByRole('link', { name: /Go to Home/ });
    await user.tab();
    expect(home).toHaveFocus();
    await user.keyboard('{Enter}');
    expect(router.state.location.pathname).toBe('/');
    expect(await screen.findByTestId('pw-portal-on')).toBeInTheDocument();
  });

  it('speaks Spanish when the locale is es', async () => {
    renderAt('/', 'es');
    expect(await screen.findByRole('heading', { level: 1 })).toHaveTextContent(
      portalEs['portal.scaffold.title'] ?? 'missing'
    );
    expect(document.documentElement.lang).toBe('es');
  });

  it('routes in the URL hash, so the site serves one page for every route', async () => {
    window.location.hash = '#/no-such-page';
    render(
      <App
        locale="en"
        transport={createMockTransport({ session: () => null })}
        strictMessages
      />
    );
    expect(
      await screen.findByRole('heading', { name: "We can't find that page" })
    ).toBeInTheDocument();
  });

  it('gives pages the generated Portal client', () => {
    let seen: unknown = null;
    function Probe() {
      seen = usePortalClient();
      return <PortalIsOnPage />;
    }
    const router = createMemoryRouter([{ path: '/', element: <Probe /> }]);
    render(
      <PortalProviders
        locale="en"
        transport={createMockTransport({ session: () => null })}
        strictMessages
      >
        <RouterProvider router={router} />
      </PortalProviders>
    );
    expect(seen).toHaveProperty('portalIdentity');
  });

  it('refuses usePortalClient outside the providers', () => {
    function Probe() {
      usePortalClient();
      return null;
    }
    expect(() => render(<Probe />)).toThrow(/PortalProviders/);
  });
});

describe('routes', () => {
  it('uses src/routes.tsx when the file exists', () => {
    const routes = [{ path: '/', element: null }];
    expect(pickRoutes({ './routes.tsx': { routes } })).toBe(routes);
  });

  it("uses the 'portal is on' page when it does not", () => {
    expect(pickRoutes({})).toBe(SCAFFOLD_ROUTES);
    expect(pickRoutes()).toBe(
      existsSync(resolve(__dirname, 'routes.tsx'))
        ? pickRoutes()
        : SCAFFOLD_ROUTES
    );
  });
});

describe("the Console's kit in the portal (decision D1)", () => {
  const CONSOLE_SRC = resolve(
    __dirname,
    '../../../../../../core/main/default/uiBundles/PW_Console/src'
  );
  const KIT = resolve(__dirname, '../node_modules/@portwood/kit');

  it('@/ui, @/wizard, and @/i18n are links to the Console kit', () => {
    for (const folder of ['ui', 'wizard', 'i18n']) {
      expect(lstatSync(resolve(KIT, folder)).isSymbolicLink()).toBe(true);
      expect(realpathSync(resolve(KIT, folder))).toBe(
        realpathSync(resolve(CONSOLE_SRC, folder))
      );
    }
    expect(kit.Button).toBeDefined();
    expect(wizard.Wizard).toBeTypeOf('function');
  });

  it('the portal has no copy of the kit', () => {
    for (const folder of ['ui', 'wizard']) {
      expect(existsSync(resolve(__dirname, folder))).toBe(false);
    }
    expect(existsSync(resolve(__dirname, 'i18n/index.ts'))).toBe(false);
  });

  it('the i18n runtime reads the portal catalog, not the Console copy', () => {
    expect(defaultCatalog.en).toBe(portalEn);
    expect(defaultCatalog.es).toBe(portalEs);
    expect(
      createTranslator('en', { strict: true }).t('portal.scaffold.title')
    ).toBe('The volunteer portal is on');
  });
});
