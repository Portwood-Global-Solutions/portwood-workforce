import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Card,
  Heading,
  HowItWorks,
  Icon,
  Notice,
  Page,
  usePageHelp,
} from '@/ui';
import { useWizardAdapters, type WizardDraft } from '@/wizard';
import { apiErrorMessage } from '@/api/ApiProvider';
import {
  buildMenu,
  draftLink,
  MENU_SECTION_LABELS,
  menuBySection,
  useConsoleScreens,
} from '@/console/navigation';
import { HOME_HELP } from '@/screens/home/HomeScreen';
import { HomeTodos } from '@/screens/home/HomeTodos';
import './homePage.css';

type DraftsState =
  | { status: 'loading' }
  | { status: 'loaded'; drafts: WizardDraft[] }
  | { status: 'failed'; message: string };

/** Today, where the one blue button on Home goes. */
const TODAY_PATH = 'today';

/**
 * Home: one blue button (check people in today), the to-do list (INS-004),
 * the drafts to finish, and every other task as a plain link by section.
 */
export function HomePage() {
  const { t, formatDate } = useI18n();
  usePageHelp(HOME_HELP);
  const { drafts } = useWizardAdapters();
  const screens = useConsoleScreens();
  const groups = useMemo(() => menuBySection(buildMenu(screens)), [screens]);
  const hasToday = screens.some(screen => screen.path === TODAY_PATH);
  const [today] = useState(() => new Date());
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
    <Page
      title={t('common.home.title')}
      eyebrow={formatDate(today, 'full')}
      icon="home"
      intro={t('common.home.intro')}
      actions={
        hasToday && (
          <ButtonLink
            variant="go"
            to={`/${TODAY_PATH}`}
            icon="check"
            label={t('console.home.primary')}
          />
        )
      }
    >
      <HowItWorks
        title={t('console.home.how.title')}
        steps={[
          t('console.home.how.todos'),
          t('console.home.how.drafts'),
          t('console.home.how.menu'),
        ]}
      />
      <div className="pw-home">
        <div className="pw-home__main">
          <HomeTodos />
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
        <Card
          title={t('console.home.tasks.title')}
          icon="list"
          className="pw-home__tasks"
        >
          {groups.length === 0 && (
            <p className="pw-muted">{t('console.home.tasks.empty')}</p>
          )}
          {groups.map(group => (
            <section key={group.section} className="pw-home__group">
              <Heading level={3}>
                {t(MENU_SECTION_LABELS[group.section])}
              </Heading>
              <ul className="pw-home__links">
                {group.items.map(item => (
                  <li key={item.to}>
                    <Link to={item.to} className="pw-home__link">
                      <Icon name={item.icon} size="sm" />
                      <span>{t(item.labelKey)}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            </section>
          ))}
        </Card>
      </div>
    </Page>
  );
}
