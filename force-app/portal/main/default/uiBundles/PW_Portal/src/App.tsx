import { useMemo, type ReactNode } from 'react';
import {
  createHashRouter,
  RouterProvider,
  type RouteObject,
} from 'react-router';
import type { PwTransport } from '@/api/generated';
import { ApiProvider } from '@/api/ApiProvider';
import type { SessionStore } from '@/portal/session';
import { I18nProvider, useI18n, type Locale } from '@/i18n';
import {
  ButtonLink,
  createBundledHelpAdapter,
  HelpProvider,
  Page,
  ToastProvider,
  type HelpAdapter,
} from '@/ui';
import {
  createMemoryDraftAdapter,
  createStaticCustomFieldsAdapter,
  WizardAdaptersContext,
  type WizardAdapters,
} from '@/wizard';

export { usePortalClient } from '@/api/ApiProvider';

/** No portal help articles ship yet, so the help index starts empty. */
function emptyHelp(): HelpAdapter {
  return createBundledHelpAdapter({ version: 1, articles: {}, screens: {} });
}

/**
 * Portal wizards keep drafts for this tab only and ask for no custom fields,
 * until a portal card wires them to a service.
 */
function tabOnlyWizardAdapters(): WizardAdapters {
  return {
    drafts: createMemoryDraftAdapter(),
    customFields: createStaticCustomFieldsAdapter(),
  };
}

export interface PortalProvidersProps {
  locale: Locale;
  /** Where calls go. Left out: fixtures in Vitest and dev, the org on the site (ApiProvider). */
  transport?: PwTransport;
  /** The session store. Left out: this tab's. */
  session?: SessionStore;
  helpAdapter?: HelpAdapter;
  wizardAdapters?: WizardAdapters;
  /** Throw on a missing message (tests). */
  strictMessages?: boolean;
  children: ReactNode;
}

/** Everything a portal page expects above it. */
export function PortalProviders({
  locale,
  transport,
  session,
  helpAdapter,
  wizardAdapters,
  strictMessages,
  children,
}: PortalProvidersProps) {
  const help = useMemo(() => helpAdapter ?? emptyHelp(), [helpAdapter]);
  const adapters = useMemo(
    () => wizardAdapters ?? tabOnlyWizardAdapters(),
    [wizardAdapters]
  );
  return (
    <I18nProvider locale={locale} strict={strictMessages}>
      <ApiProvider transport={transport} session={session}>
        <ToastProvider>
          <HelpProvider adapter={help}>
            <WizardAdaptersContext.Provider value={adapters}>
              {children}
            </WizardAdaptersContext.Provider>
          </HelpProvider>
        </ToastProvider>
      </ApiProvider>
    </I18nProvider>
  );
}

/** The page the portal shows until its own pages are plugged in. */
export function PortalIsOnPage() {
  const { t } = useI18n();
  return (
    <main id="pw-main" data-testid="pw-portal-on">
      <Page
        title={t('portal.scaffold.title')}
        intro={t('portal.scaffold.body')}
      />
    </main>
  );
}

/** Any route the portal does not have. */
export function PortalNotFoundPage() {
  const { t } = useI18n();
  return (
    <main id="pw-main">
      <Page
        title={t('common.notFound.title')}
        intro={t('common.notFound.body')}
      >
        <ButtonLink
          variant="go"
          to="/"
          icon="home"
          label={t('common.action.goHome')}
        />
      </Page>
    </main>
  );
}

export const SCAFFOLD_ROUTES: RouteObject[] = [
  { path: '/', element: <PortalIsOnPage /> },
  { path: '*', element: <PortalNotFoundPage /> },
];

type RoutesModule = { routes?: RouteObject[] };

/** src/routes.tsx, once a card adds it (POR-001). Vite finds it at build time. */
const ROUTES_FILE = import.meta.glob<RoutesModule>('./routes.tsx', {
  eager: true,
});

/** The routes from src/routes.tsx when that file exists, else the scaffold's. */
export function pickRoutes(
  modules: Record<string, RoutesModule> = ROUTES_FILE
): RouteObject[] {
  return modules['./routes.tsx']?.routes ?? SCAFFOLD_ROUTES;
}

export interface AppProps extends Omit<PortalProvidersProps, 'children'> {
  routes?: RouteObject[];
}

/**
 * The portal: providers plus a hash router. Routes live after the # so the
 * site serves index.html for every page: {{site}}/#/shifts.
 */
export function App({ routes, ...providers }: AppProps) {
  const router = useMemo(
    () => createHashRouter(routes ?? pickRoutes()),
    [routes]
  );
  return (
    <PortalProviders {...providers}>
      <RouterProvider router={router} />
    </PortalProviders>
  );
}
