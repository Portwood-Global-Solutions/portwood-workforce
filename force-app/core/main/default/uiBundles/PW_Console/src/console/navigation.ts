import { createContext, useContext, type ReactNode } from 'react';
import type { MessageKey } from '@/i18n';
import type { IconName } from '@/ui';

/** The menu's sections, in the order the menu and Home show them. */
export const MENU_SECTIONS = [
  'shifts',
  'events',
  'people',
  'hours',
  'messages',
  'reports',
  'setup',
] as const;

export type MenuSection = (typeof MENU_SECTIONS)[number];

/** The catalog key of each section's name. */
export const MENU_SECTION_LABELS: Record<MenuSection, MessageKey> = {
  shifts: 'console.menu.section.shifts',
  events: 'console.menu.section.events',
  people: 'console.menu.section.people',
  hours: 'console.menu.section.hours',
  messages: 'console.menu.section.messages',
  reports: 'console.menu.section.reports',
  setup: 'console.menu.section.setup',
};

/** Each section's icon on its menu tab. */
export const MENU_SECTION_ICONS: Record<MenuSection, IconName> = {
  shifts: 'calendar',
  events: 'ticket',
  people: 'people',
  hours: 'clock',
  messages: 'message',
  reports: 'chart',
  setup: 'settings',
};

/** A screen's place in the menu and on Home. */
export interface ScreenMenuEntry {
  section: MenuSection;
  /** The catalog key of the task's name, such as "Start a new program". */
  labelKey: MessageKey;
  /** Every menu item has words and an icon. */
  icon: IconName;
  /** Lower comes first within the section. Default 100. */
  order?: number;
}

/**
 * What a screen folder's route.tsx exports as `route` (or `routes`, for more
 * than one). The shell finds every src/screens/<key>/route.tsx, so no shared
 * route table or menu file names a screen.
 */
export interface ConsoleScreenRoute {
  /** The hash route without the leading slash, such as "programs/new". */
  path: string;
  element: ReactNode;
  /** Left out: the route works but is not in the menu or on Home. */
  menu?: ScreenMenuEntry;
  /** Wizards whose drafts this screen opens, as `<path>?draft=<draftId>`. */
  wizardIds?: string[];
  /** The slug of the how-to article in docs/how-to that the Help button opens. */
  help?: string;
}

/** The exports the shell reads from a route.tsx. */
export interface ScreenRouteModule {
  route?: ConsoleScreenRoute;
  routes?: ConsoleScreenRoute[];
}

/** One menu entry, ready for the shell. */
export interface MenuItem {
  to: string;
  section: MenuSection;
  labelKey: MessageKey;
  icon: IconName;
}

/** Normalizes a path to "/programs/new". */
export function routeTo(path: string): string {
  return path.startsWith('/') ? path : `/${path}`;
}

/** Every screen route the modules export, sorted by path so the order never depends on the file system. */
export function collectScreenRoutes(
  modules: Record<string, ScreenRouteModule>
): ConsoleScreenRoute[] {
  return Object.keys(modules)
    .sort()
    .flatMap(file => {
      const mod = modules[file];
      return [...(mod?.route ? [mod.route] : []), ...(mod?.routes ?? [])];
    });
}

/** The menu: screens with a menu entry, by section, then order, then path. */
export function buildMenu(screens: ConsoleScreenRoute[]): MenuItem[] {
  return screens
    .filter(
      (screen): screen is ConsoleScreenRoute & { menu: ScreenMenuEntry } =>
        screen.menu !== undefined
    )
    .map(screen => ({ screen, menu: screen.menu }))
    .sort(
      (a, b) =>
        MENU_SECTIONS.indexOf(a.menu.section) -
          MENU_SECTIONS.indexOf(b.menu.section) ||
        (a.menu.order ?? 100) - (b.menu.order ?? 100) ||
        a.screen.path.localeCompare(b.screen.path)
    )
    .map(({ screen, menu }) => ({
      to: routeTo(screen.path),
      section: menu.section,
      labelKey: menu.labelKey,
      icon: menu.icon,
    }));
}

/** Menu items grouped by section, in section order, leaving out empty sections. */
export function menuBySection(
  menu: MenuItem[]
): { section: MenuSection; items: MenuItem[] }[] {
  return MENU_SECTIONS.map(section => ({
    section,
    items: menu.filter(item => item.section === section),
  })).filter(group => group.items.length > 0);
}

/** Where a draft opens: the screen that runs its wizard, or null when none does. */
export function draftLink(
  screens: ConsoleScreenRoute[],
  wizardId: string,
  draftId: string
): string | null {
  const screen = screens.find(s => s.wizardIds?.includes(wizardId));
  return screen
    ? `${routeTo(screen.path)}?draft=${encodeURIComponent(draftId)}`
    : null;
}

/** The screen folders in this build. */
export function discoverScreenRoutes(): ConsoleScreenRoute[] {
  return collectScreenRoutes(
    import.meta.glob<ScreenRouteModule>('../screens/*/route.tsx', {
      eager: true,
    })
  );
}

/** The screens the shell routes to, for the menu and Home. */
export const ConsoleScreensContext = createContext<ConsoleScreenRoute[]>([]);

/** The Console's screen routes, from the shell. */
export function useConsoleScreens(): ConsoleScreenRoute[] {
  return useContext(ConsoleScreensContext);
}
