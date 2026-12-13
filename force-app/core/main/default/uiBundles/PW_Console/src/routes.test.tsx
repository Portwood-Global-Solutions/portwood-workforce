import { useEffect, useState } from 'react';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { renderRoutes } from '@/test/render';
import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleClient } from '@/api/generated';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { useI18n } from '@/i18n';
import {
  createMemoryDraftAdapter,
  createMockWizardAdapters,
  createStaticCustomFieldsAdapter,
  useWizardAdapters,
} from '@/wizard';
import {
  createConsoleRoutes,
  DemoAdapters,
  demoScreenRoute,
  routes,
} from './routes';

/** A screen that shows how many required fields its adapters give it. */
function FieldsProbe() {
  const { t } = useI18n();
  const { customFields } = useWizardAdapters();
  const [count, setCount] = useState<number | null>(null);
  useEffect(() => {
    void customFields
      .getRequiredFields({ objectApiName: 'PW_Shift__c' })
      .then(fields => setCount(fields.length));
  }, [customFields]);
  return (
    <h1>
      {t('common.home.title')} {count ?? ''}
    </h1>
  );
}

const clients: ConsoleClient[] = [];
function ClientProbe() {
  const { t } = useI18n();
  clients.push(useConsoleClient());
  return <h1>{t('common.notFound.title')}</h1>;
}

const sampleScreen: ConsoleScreenRoute = {
  path: 'sample',
  element: <FieldsProbe />,
  menu: {
    section: 'shifts',
    labelKey: 'common.demo.shift.title',
    icon: 'repeat',
  },
};
const otherScreen: ConsoleScreenRoute = {
  path: 'other',
  element: <ClientProbe />,
  menu: { section: 'events', labelKey: 'common.home.title', icon: 'calendar' },
};

describe('Console routes', () => {
  it('puts a new screen folder in the menu and at its route', async () => {
    const user = userEvent.setup();
    const { router } = renderRoutes(createConsoleRoutes([sampleScreen]));
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    const link = within(menu).getByRole('link', {
      name: 'New shift schedule',
    });
    expect(link).toHaveAttribute('href', '/sample');
    await user.click(link);
    expect(router.state.location.pathname).toBe('/sample');
    expect(
      screen.getByRole('heading', { level: 1, name: /Home/ })
    ).toBeInTheDocument();
  });

  it('hands every screen the same client', async () => {
    clients.length = 0;
    const user = userEvent.setup();
    const sameClientScreen: ConsoleScreenRoute = {
      ...otherScreen,
      path: 'second',
      element: <ClientProbe key="second" />,
      menu: { ...otherScreen.menu!, labelKey: 'common.shell.help.title' },
    };
    renderRoutes(createConsoleRoutes([otherScreen, sameClientScreen]), {
      route: '/other',
    });
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    await user.click(within(menu).getByRole('link', { name: 'Help' }));
    await waitFor(() => expect(clients.length).toBeGreaterThanOrEqual(2));
    expect(new Set(clients).size).toBe(1);
  });

  it('shows the not-found page for an unknown route, and the menu still works', async () => {
    const user = userEvent.setup();
    const { router } = renderRoutes(createConsoleRoutes([sampleScreen]), {
      route: '/no-such-screen',
    });
    expect(
      screen.getByRole('heading', { level: 1, name: "We can't find that page" })
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Go to Home' })).toHaveAttribute(
      'href',
      '/'
    );
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    await user.click(
      within(menu).getByRole('link', { name: 'New shift schedule' })
    );
    expect(router.state.location.pathname).toBe('/sample');
  });

  it('gives the demo route alone the sample Grant number field', async () => {
    const wizardAdapters = createMockWizardAdapters({
      drafts: createMemoryDraftAdapter(),
      customFields: createStaticCustomFieldsAdapter(),
    });
    const demoProbe: ConsoleScreenRoute = {
      ...demoScreenRoute,
      path: 'demo-probe',
      element: <FieldsProbe />,
    };
    renderRoutes(
      createConsoleRoutes([
        sampleScreen,
        {
          ...demoProbe,
          element: <DemoAdapters>{demoProbe.element}</DemoAdapters>,
        },
      ]),
      { wizardAdapters, route: '/demo-probe' }
    );
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Home 1' })
    ).toBeInTheDocument();
  });

  it('gives every other route the app adapters', async () => {
    renderRoutes(createConsoleRoutes([sampleScreen]), {
      wizardAdapters: createMockWizardAdapters(),
      route: '/sample',
    });
    expect(
      await screen.findByRole('heading', { level: 1, name: 'Home 0' })
    ).toBeInTheDocument();
  });

  it('keeps the demo route for the CON-000 script', async () => {
    renderRoutes(routes, { route: '/demo/new-shift-schedule' });
    expect(
      await screen.findByRole('heading', {
        level: 2,
        name: 'Which program is this for?',
      })
    ).toBeInTheDocument();
    expect(demoScreenRoute.menu).toBeUndefined();
  });
});
