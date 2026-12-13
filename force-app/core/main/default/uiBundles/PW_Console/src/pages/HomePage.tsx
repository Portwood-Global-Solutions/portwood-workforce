import { useEffect, useState } from 'react';
import { useI18n } from '@/i18n';
import { ButtonLink, Card, Icon, Page } from '@/ui';
import { useWizardAdapters, type WizardDraft } from '@/wizard';
import { CONSOLE_ROUTES } from '@/console/consoleUrls';
import { NEW_SHIFT_SCHEDULE_ID } from '@/demo/newShiftSchedule';

/** Home is a to-do list. In Movement 0 it starts the demo wizard and lists drafts. */
export function HomePage() {
  const { t } = useI18n();
  const { drafts } = useWizardAdapters();
  const [saved, setSaved] = useState<WizardDraft[] | null>(null);

  useEffect(() => {
    let active = true;
    drafts
      .listDrafts(NEW_SHIFT_SCHEDULE_ID)
      .then(list => active && setSaved(list))
      .catch(() => active && setSaved([]));
    return () => {
      active = false;
    };
  }, [drafts]);

  return (
    <Page title={t('common.home.title')} intro={t('common.home.intro')}>
      <div className="pw-grid">
        <Card
          title={t('common.home.demo.title')}
          icon="list"
          actions={
            <ButtonLink
              variant="go"
              to={CONSOLE_ROUTES.newShiftScheduleDemo}
              icon="add"
              label={t('common.demo.shift.title')}
            />
          }
        >
          <p>{t('common.home.demo.body')}</p>
        </Card>
        <Card title={t('common.home.drafts.title')} icon="draft">
          {saved === null && (
            <p role="status" className="pw-muted">
              <Icon name="loading" size="sm" />
              {t('common.table.loading')}
            </p>
          )}
          {saved?.length === 0 && (
            <p className="pw-muted">{t('common.home.drafts.empty')}</p>
          )}
          {saved && saved.length > 0 && (
            <ul className="pw-draft-list">
              {saved.map(draft => (
                <li key={draft.draftId} className="pw-draft-list__item">
                  <span>
                    {t('common.home.drafts.item', {
                      title: draft.title,
                      step: draft.stepNumber,
                    })}
                  </span>
                  <ButtonLink
                    variant="go"
                    to={`${CONSOLE_ROUTES.newShiftScheduleDemo}?draft=${encodeURIComponent(draft.draftId ?? '')}`}
                    icon="next"
                    iconPosition="end"
                    label={t('common.action.finish')}
                  />
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </Page>
  );
}
