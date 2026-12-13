import { useMemo } from 'react';
import { Outlet } from 'react-router';
import { useI18n } from '@/i18n';
import { PageShell, type ShellNavItem } from '@/ui';
import { CONSOLE_ROUTES, consoleScreenKeys } from './consoleUrls';
import { buildMenu, useConsoleScreens } from './navigation';

/** The Console frame around every page: Home, then each screen's menu entry by section. */
export function ConsoleLayout() {
  const { t } = useI18n();
  const screens = useConsoleScreens();
  const nav = useMemo<ShellNavItem[]>(
    () => [
      {
        to: CONSOLE_ROUTES.home,
        label: t('common.shell.nav.home'),
        icon: 'home',
        end: true,
      },
      ...buildMenu(screens).map(item => ({
        to: item.to,
        label: t(item.labelKey),
        icon: item.icon,
      })),
    ],
    [screens, t]
  );
  return (
    <PageShell
      appName={t('common.app.name')}
      productName={t('common.app.product')}
      nav={nav}
      screenKeys={consoleScreenKeys}
    >
      <Outlet />
    </PageShell>
  );
}
