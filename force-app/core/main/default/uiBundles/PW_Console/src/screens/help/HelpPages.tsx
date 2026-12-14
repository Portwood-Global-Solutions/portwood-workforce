import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router';
import { useI18n } from '@/i18n';
import {
  Card,
  getArticle,
  Icon,
  Notice,
  Page,
  useHelp,
  type HelpIndex,
} from '@/ui';
import './helpPages.css';

type IndexState =
  | { status: 'loading' }
  | { status: 'ready'; index: HelpIndex }
  | { status: 'failed' };

/** The help index the app ships (PW_Help), loaded once per page. */
function useHelpIndex(): IndexState {
  const { adapter } = useHelp();
  const [state, setState] = useState<IndexState>({ status: 'loading' });
  useEffect(() => {
    let active = true;
    adapter
      .loadIndex()
      .then(index => active && setState({ status: 'ready', index }))
      .catch(() => active && setState({ status: 'failed' }));
    return () => {
      active = false;
    };
  }, [adapter]);
  return state;
}

function IndexStatus({ state }: { state: IndexState }) {
  const { t } = useI18n();
  if (state.status === 'loading') {
    return (
      <p role="status" className="pw-muted">
        <Icon name="loading" size="sm" />
        {t('common.help.loading')}
      </p>
    );
  }
  if (state.status === 'failed') {
    return (
      <Notice tone="danger" role="alert">
        <p>{t('common.help.failed')}</p>
      </Notice>
    );
  }
  return null;
}

/** #/help: every how-to article, by title, each a link to its page. */
export function HelpIndexScreen() {
  const { t } = useI18n();
  const state = useHelpIndex();
  const articles =
    state.status === 'ready'
      ? Object.entries(state.index.articles).sort(([, a], [, b]) =>
          a.title.localeCompare(b.title)
        )
      : [];
  return (
    <Page
      title={t('help.index.title')}
      icon="help"
      intro={t('help.index.intro')}
    >
      <IndexStatus state={state} />
      {state.status === 'ready' && articles.length === 0 && (
        <p className="pw-muted">{t('help.index.empty')}</p>
      )}
      {articles.length > 0 && (
        <ul className="pw-help-list" aria-label={t('help.index.caption')}>
          {articles.map(([slug, article]) => (
            <li key={slug}>
              <Link to={`/help/${slug}`} className="pw-help-list__link">
                <Icon name="article" size="sm" />
                <span>{article.title}</span>
              </Link>
              <span className="pw-muted">
                {t('help.article.steps', { count: article.steps.length })}
              </span>
            </li>
          ))}
        </ul>
      )}
    </Page>
  );
}

/** #/help/<slug>: one article, every step with its picture and its link. */
export function HelpArticleScreen() {
  const { t } = useI18n();
  const { slug = '' } = useParams();
  const { adapter } = useHelp();
  const state = useHelpIndex();
  const article =
    state.status === 'ready' ? getArticle(state.index, slug) : null;
  const next =
    state.status === 'ready' && article?.next && article.next !== 'index'
      ? getArticle(state.index, article.next)
      : null;

  if (state.status === 'ready' && !article) {
    return (
      <Page title={t('help.article.missing')} icon="help">
        <Link to="/help">{t('help.article.all')}</Link>
      </Page>
    );
  }
  return (
    <Page
      title={article?.title ?? t('help.index.title')}
      eyebrow={t('help.article.eyebrow')}
      icon="article"
    >
      <IndexStatus state={state} />
      {article && (
        <ol className="pw-help-steps">
          {article.steps.map(step => {
            const link = step.link ? adapter.link(step.link) : null;
            return (
              <li key={step.number}>
                <Card
                  title={`${t('common.help.stepNumber', { number: step.number })}: ${step.title}`}
                >
                  <p>{step.instruction}</p>
                  {step.image && (
                    <img
                      src={adapter.resourceUrl(article.resource, step.image)}
                      alt={step.alt ?? ''}
                      className="pw-help-steps__image"
                      loading="lazy"
                    />
                  )}
                  {link && (
                    <a
                      href={link.href}
                      className="pw-help-steps__link"
                      {...(link.newTab
                        ? { target: '_blank', rel: 'noopener noreferrer' }
                        : {})}
                    >
                      <Icon name="link" size="sm" />
                      {step.linkLabel ?? step.link}
                      {link.newTab && (
                        <span className="pw-visually-hidden">
                          {t('common.help.newTab')}
                        </span>
                      )}
                    </a>
                  )}
                </Card>
              </li>
            );
          })}
        </ol>
      )}
      <p className="pw-help-steps__more">
        {next && (
          <Link to={`/help/${next.slug}`}>
            {t('help.article.next', { title: next.title })}
          </Link>
        )}
        <Link to="/help">{t('help.article.all')}</Link>
      </p>
    </Page>
  );
}
