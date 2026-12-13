import { createContext, useContext, type ReactNode } from 'react';
import type { MessageKey } from '@/i18n';
import type { IconName } from '@/ui';

/**
 * Who may open a page: anyone (opportunities, events, Sign in), a signed-in
 * volunteer, or a lead volunteer (lead tools). Signed-in is the default.
 */
export type PageAccess = 'public' | 'signedIn' | 'lead';

/** A page's entry in the portal menu. */
export interface PortalMenuEntry {
  /** The catalog key of the entry's words, such as "Find a shift". */
  labelKey: MessageKey;
  /** Every menu entry has words and an icon. */
  icon: IconName;
  /** Lower comes first. Default 100. */
  order?: number;
}

/**
 * What a page folder's route.tsx exports as `route` (or `routes`, for more
 * than one). The portal finds every src/screens/<key>/route.tsx, so no shared
 * route table or menu file names a page.
 */
export interface PortalPageRoute {
  /** The hash route without the leading slash, such as "shifts". */
  path: string;
  element: ReactNode;
  /** Left out: signedIn. */
  access?: PageAccess;
  /** Left out: the route works but is not in the menu. */
  menu?: PortalMenuEntry;
}

/** The exports the portal reads from a route.tsx. */
export interface PageRouteModule {
  route?: PortalPageRoute;
  routes?: PortalPageRoute[];
}

/** Who is looking, as far as the menu and the route guard care. */
export interface Viewer {
  signedIn: boolean;
  lead: boolean;
}

/** One menu entry, ready for the layout. */
export interface MenuItem {
  to: string;
  labelKey: MessageKey;
  icon: IconName;
}

/** Normalizes a path to "/shifts". */
export function routeTo(path: string): string {
  return path.startsWith('/') ? path : `/${path}`;
}

/** Every page route the modules export, sorted by file so the order never depends on the file system. */
export function collectPageRoutes(
  modules: Record<string, PageRouteModule>
): PortalPageRoute[] {
  return Object.keys(modules)
    .sort()
    .flatMap(file => {
      const mod = modules[file];
      return [...(mod?.route ? [mod.route] : []), ...(mod?.routes ?? [])];
    });
}

/** Whether the viewer may open a page. */
export function canOpen(page: PortalPageRoute, viewer: Viewer): boolean {
  const access = page.access ?? 'signedIn';
  if (access === 'public') return true;
  if (access === 'lead') return viewer.signedIn && viewer.lead;
  return viewer.signedIn;
}

/** The menu for this viewer: the pages they may open, by order, then path. */
export function buildMenu(
  pages: PortalPageRoute[],
  viewer: Viewer
): MenuItem[] {
  return pages
    .filter(
      (page): page is PortalPageRoute & { menu: PortalMenuEntry } =>
        page.menu !== undefined && canOpen(page, viewer)
    )
    .sort(
      (a, b) =>
        (a.menu.order ?? 100) - (b.menu.order ?? 100) ||
        a.path.localeCompare(b.path)
    )
    .map(page => ({
      to: routeTo(page.path),
      labelKey: page.menu.labelKey,
      icon: page.menu.icon,
    }));
}

/** The page folders in this build. */
export function discoverPageRoutes(): PortalPageRoute[] {
  return collectPageRoutes(
    import.meta.glob<PageRouteModule>('../screens/*/route.tsx', {
      eager: true,
    })
  );
}

/** The pages the portal routes to, for the menu. */
export const PortalPagesContext = createContext<PortalPageRoute[]>([]);

/** The portal's page routes, from the shell. */
export function usePortalPages(): PortalPageRoute[] {
  return useContext(PortalPagesContext);
}
