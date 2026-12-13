import { useCallback, useMemo } from 'react';
import { matchPath, Outlet } from 'react-router';
import { useI18n } from '@/i18n';
import { PageShell, type HelpTarget, type ShellNavEntry } from '@/ui';
import { CONSOLE_ROUTES, consoleScreenKeys } from './consoleUrls';
import {
  buildMenu,
  MENU_SECTION_ICONS,
  MENU_SECTION_LABELS,
  menuBySection,
  routeTo,
  useConsoleScreens,
} from './navigation';

/** The article for pages with none of their own: how to get around the Console. */
export const CONSOLE_HELP = 'find-your-way-around-the-console';

/** The Console frame around every page: Home, then one tab per menu section. */
export function ConsoleLayout() {
  const { t } = useI18n();
  const screens = useConsoleScreens();
  const nav = useMemo<ShellNavEntry[]>(
    () => [
      {
        to: CONSOLE_ROUTES.home,
        label: t('common.shell.nav.home'),
        icon: 'home',
        end: true,
      },
      ...menuBySection(buildMenu(screens)).map(group => ({
        id: group.section,
        label: t(MENU_SECTION_LABELS[group.section]),
        icon: MENU_SECTION_ICONS[group.section],
        items: group.items.map(item => ({
          to: item.to,
          label: t(item.labelKey),
          icon: item.icon,
        })),
      })),
    ],
    [screens, t]
  );
  const routeHelp = useCallback(
    (pathname: string): HelpTarget | null => {
      const screen = screens.find(
        s => s.help && matchPath(routeTo(s.path), pathname)
      );
      // Home, Not found, and any page with no article of its own get the
      // Console tour, so the Help button never opens an empty panel.
      return { slug: screen?.help ?? CONSOLE_HELP };
    },
    [screens]
  );
  return (
    <PageShell
      appName={t('common.app.name')}
      productName={t('common.app.product')}
      nav={nav}
      screenKeys={consoleScreenKeys}
      routeHelp={routeHelp}
    >
      <Outlet />
    </PageShell>
  );
}
