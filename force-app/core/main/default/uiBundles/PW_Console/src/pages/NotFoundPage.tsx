import { useI18n } from '@/i18n';
import { ButtonLink, Page } from '@/ui';
import { CONSOLE_ROUTES } from '@/console/consoleUrls';

export function NotFoundPage() {
  const { t } = useI18n();
  return (
    <Page title={t('common.notFound.title')} intro={t('common.notFound.body')}>
      <ButtonLink
        variant="go"
        to={CONSOLE_ROUTES.home}
        icon="home"
        label={t('common.action.goHome')}
      />
    </Page>
  );
}
