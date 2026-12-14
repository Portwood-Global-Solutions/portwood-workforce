import { useI18n } from '@/i18n';
import { Page, usePageHelp } from '@/ui';
import { HomeTodos } from './HomeTodos';

export const HOME_HELP = 'start-your-day-on-the-console-home-page';

/** The Home to-do list on its own page, at #/home. */
export function HomeScreen() {
  const { t } = useI18n();
  usePageHelp(HOME_HELP);
  return (
    <Page title={t('common.home.title')} intro={t('common.home.intro')}>
      <HomeTodos />
    </Page>
  );
}
