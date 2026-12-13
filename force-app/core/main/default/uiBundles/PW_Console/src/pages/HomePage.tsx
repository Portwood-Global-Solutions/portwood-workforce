import { useCallback, useEffect, useMemo, useState } from 'react';
import { useI18n } from '@/i18n';
import { Button, ButtonLink, Card, Heading, Icon, Notice, Page } from '@/ui';
import { useWizardAdapters, type WizardDraft } from '@/wizard';
import { apiErrorMessage } from '@/api/ApiProvider';
import {
  buildMenu,
  draftLink,
  MENU_SECTION_LABELS,
  menuBySection,
  useConsoleScreens,
} from '@/console/navigation';

type DraftsState =
  | { status: 'loading' }
  | { status: 'loaded'; drafts: WizardDraft[] }
  | { status: 'failed'; message: string };

/**
 * Home: a blue button for each task in the menu, and the drafts to finish.
 * The INS-004 home screen takes this route later.
 */
export function HomePage() {
  const { t } = useI18n();
  const { drafts } = useWizardAdapters();
  const screens = useConsoleScreens();
  const groups = useMemo(() => menuBySection(buildMenu(screens)), [screens]);
  const [state, setState] = useState<DraftsState>({ status: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const retry = useCallback(() => {
    setState({ status: 'loading' });
    setAttempt(n => n + 1);
  }, []);

  useEffect(() => {
    let active = true;
    drafts
      .listDrafts()
      .then(list => active && setState({ status: 'loaded', drafts: list }))
      .catch(
        (error: unknown) =>
          active &&
          setState({ status: 'failed', message: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [drafts, t, attempt]);

  return (
    <Page title={t('common.home.title')} intro={t('common.home.intro')}>
      <div className="pw-grid">
        <Card title={t('console.home.tasks.title')} icon="list">
          {groups.length === 0 && (
            <p className="pw-muted">{t('console.home.tasks.empty')}</p>
          )}
          {groups.map(group => (
            <section key={group.section}>
              <Heading level={3}>
                {t(MENU_SECTION_LABELS[group.section])}
              </Heading>
              <ul className="pw-draft-list">
                {group.items.map(item => (
                  <li key={item.to} className="pw-draft-list__item">
                    <ButtonLink
                      variant="go"
                      to={item.to}
                      icon={item.icon}
                      label={t(item.labelKey)}
                    />
                  </li>
                ))}
              </ul>
            </section>
          ))}
        </Card>
        <Card title={t('common.home.drafts.title')} icon="draft">
          {state.status === 'loading' && (
            <p role="status" className="pw-muted">
              <Icon name="loading" size="sm" />
              {t('common.table.loading')}
            </p>
          )}
          {state.status === 'failed' && (
            <>
              <Notice tone="danger" role="alert">
                <p>{state.message}</p>
              </Notice>
              <Button
                icon="retry"
                label={t('common.action.retry')}
                onClick={retry}
              />
            </>
          )}
          {state.status === 'loaded' && state.drafts.length === 0 && (
            <p className="pw-muted">{t('common.home.drafts.empty')}</p>
          )}
          {state.status === 'loaded' && state.drafts.length > 0 && (
            <ul className="pw-draft-list">
              {state.drafts.map(draft => {
                const to = draftLink(
                  screens,
                  draft.wizardId,
                  draft.draftId ?? ''
                );
                return (
                  <li
                    key={draft.draftId ?? draft.title}
                    className="pw-draft-list__item"
                  >
                    <span>
                      {t('common.home.drafts.item', {
                        title: draft.title,
                        step: draft.stepNumber,
                      })}
                    </span>
                    {to ? (
                      <ButtonLink
                        variant="go"
                        to={to}
                        icon="next"
                        iconPosition="end"
                        label={t('common.action.finish')}
                      />
                    ) : (
                      <span className="pw-muted">
                        {t('console.home.drafts.noScreen')}
                      </span>
                    )}
                  </li>
                );
              })}
            </ul>
          )}
        </Card>
      </div>
    </Page>
  );
}
