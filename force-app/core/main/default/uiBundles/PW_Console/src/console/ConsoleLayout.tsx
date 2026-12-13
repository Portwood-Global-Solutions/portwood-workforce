import { Outlet } from 'react-router';
import { useI18n } from '@/i18n';
import { PageShell } from '@/ui';
import { CONSOLE_ROUTES, consoleScreenKeys } from './consoleUrls';

/** The Console frame around every page. */
export function ConsoleLayout() {
  const { t } = useI18n();
  return (
    <PageShell
      appName={t('common.app.name')}
      productName={t('common.app.product')}
      nav={[
        {
          to: CONSOLE_ROUTES.home,
          label: t('common.shell.nav.home'),
          icon: 'home',
          end: true,
        },
      ]}
      screenKeys={consoleScreenKeys}
    >
      <Outlet />
    </PageShell>
  );
}
