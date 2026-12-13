import type { ReactNode } from 'react';
import { Navigate, type RouteObject } from 'react-router';
import { useSessionStore } from '@/api/ApiProvider';
import { useI18n } from '@/i18n';
import { Notice, Page } from '@/ui';
import { PortalNotFoundPage } from './App';
import {
  canOpen,
  discoverPageRoutes,
  PortalPagesContext,
  routeTo,
  type PortalPageRoute,
} from './portal/navigation';
import { PortalLayout, toViewer, usePortalViewer } from './portal/PortalLayout';
import { SIGN_IN_PATH, takeLinkKey, useSession } from './portal/session';

// An emailed sign-in link ({site}/sign-in#link=<key>) carries its key in the
// hash. Take it before the hash router reads the address, so the key leaves
// the address bar at once and the router starts on Sign in.
takeLinkKey();

/** The portal home page. */
export function PortalHomePage() {
  const { t } = useI18n();
  return (
    <Page
      title={t('portal.shell.home.title')}
      intro={t('portal.shell.home.intro')}
    />
  );
}

/**
 * Opens a page only for someone allowed to see it. A signed-out person who
 * opens a signed-in page goes to Sign in; nothing signed-in is called first.
 */
export function PageGate({
  page,
  children,
}: {
  page: PortalPageRoute;
  children: ReactNode;
}) {
  const { t } = useI18n();
  const session = useSession(useSessionStore());
  const viewer = usePortalViewer();
  const access = page.access ?? 'signedIn';
  if (access === 'public') return <>{children}</>;
  if (!session) return <Navigate to={SIGN_IN_PATH} replace />;
  if (viewer.status === 'checking' || viewer.status === 'signedOut') {
    return (
      <Notice tone="info" role="status">
        {t('portal.shell.loading')}
      </Notice>
    );
  }
  if (!canOpen(page, toViewer(viewer))) return <PortalNotFoundPage />;
  return <>{children}</>;
}

/** The hash routes for the given pages, inside the portal layout. */
export function buildRoutes(pages: PortalPageRoute[]): RouteObject[] {
  return [
    {
      path: '/',
      element: (
        <PortalPagesContext.Provider value={pages}>
          <PortalLayout />
        </PortalPagesContext.Provider>
      ),
      children: [
        { index: true, element: <PortalHomePage /> },
        ...pages.map(page => ({
          path: routeTo(page.path),
          element: <PageGate page={page}>{page.element}</PageGate>,
        })),
        { path: '*', element: <PortalNotFoundPage /> },
      ],
    },
  ];
}

/** Every page folder's route.tsx (src/screens/<key>/route.tsx), in the layout. */
export const routes: RouteObject[] = buildRoutes(discoverPageRoutes());
