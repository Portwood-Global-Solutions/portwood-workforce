import { createContext, useContext, useMemo, type ReactNode } from 'react';
import {
  createHashRouter,
  RouterProvider,
  type RouteObject,
} from 'react-router';
import {
  createPortalClient,
  type PortalClient,
  type PwTransport,
} from '@/api/generated';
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

const PortalClientContext = createContext<PortalClient | null>(null);

/** The generated Portal client the app was given (mock transport in Vitest and dev, fetch in the org). */
export function usePortalClient(): PortalClient {
  const client = useContext(PortalClientContext);
  if (!client)
    throw new Error('usePortalClient needs PortalProviders above it.');
  return client;
}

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
  transport: PwTransport;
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
  helpAdapter,
  wizardAdapters,
  strictMessages,
  children,
}: PortalProvidersProps) {
  const client = useMemo(() => createPortalClient(transport), [transport]);
  const help = useMemo(() => helpAdapter ?? emptyHelp(), [helpAdapter]);
  const adapters = useMemo(
    () => wizardAdapters ?? tabOnlyWizardAdapters(),
    [wizardAdapters]
  );
  return (
    <I18nProvider locale={locale} strict={strictMessages}>
      <PortalClientContext.Provider value={client}>
        <ToastProvider>
          <HelpProvider adapter={help}>
            <WizardAdaptersContext.Provider value={adapters}>
              {children}
            </WizardAdaptersContext.Provider>
          </HelpProvider>
        </ToastProvider>
      </PortalClientContext.Provider>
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
