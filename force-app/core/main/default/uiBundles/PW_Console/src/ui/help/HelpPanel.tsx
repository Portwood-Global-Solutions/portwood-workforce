import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { Link } from 'react-router';
import { useI18n } from '@/i18n';
import { Button, LinkButton } from '../Button';
import { cx } from '../cx';
import { Icon } from '../Icon';
import { findScreenHelp, getArticle, HELP_INDEX_RESOURCE } from './helpIndex';
import { useHelp } from './HelpProvider';
import type { HelpArticle, HelpIndex, ResolvedHelpLink } from './types';
import { VisuallyHidden } from '../VisuallyHidden';

type IndexState =
  | { status: 'loading' }
  | { status: 'ready'; index: HelpIndex }
  | { status: 'failed' };

/**
 * The in-app help panel beside the page. It shows the how-to article that
 * ships in the package (static resources PW_Help and PW_Help_<slug>) and
 * points at the step for the screen on view.
 */
export function HelpPanel() {
  const { t } = useI18n();
  const help = useHelp();
  const titleId = useId();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const [state, setState] = useState<IndexState>({ status: 'loading' });
  const { adapter, request, isOpen, close } = help;

  useEffect(() => {
    if (!isOpen) return;
    let active = true;
    adapter
      .loadIndex()
      .then(index => active && setState({ status: 'ready', index }))
      .catch(() => active && setState({ status: 'failed' }));
    return () => {
      active = false;
    };
  }, [adapter, isOpen]);

  useEffect(() => {
    if (isOpen) headingRef.current?.focus();
  }, [isOpen, request]);

  useEffect(() => {
    if (!isOpen) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') close();
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [isOpen, close]);

  if (!request) return null;

  let article: HelpArticle | null = null;
  let step: number | undefined;
  if (state.status === 'ready') {
    const target =
      'target' in request
        ? request.target
        : (help.pageTarget ?? findScreenHelp(state.index, request.screenKeys));
    if (target) {
      article = getArticle(state.index, target.slug);
      step = target.step;
    }
  }
  const nextArticle =
    state.status === 'ready' && article?.next && article.next !== 'index'
      ? getArticle(state.index, article.next)
      : null;

  return (
    <aside className="pw-help-panel" aria-labelledby={titleId}>
      <div className="pw-help-panel__header">
        <h2
          id={titleId}
          ref={headingRef}
          tabIndex={-1}
          className="pw-help-panel__title"
        >
          <Icon name="help" />
          {t('common.shell.help.title')}
        </h2>
        <Button
          icon="close"
          label={t('common.shell.help.close')}
          onClick={close}
        />
      </div>
      <div
        className="pw-help-panel__body"
        aria-live="polite"
        aria-busy={state.status === 'loading' || undefined}
      >
        {state.status === 'loading' && (
          <p className="pw-help-panel__status">
            <Icon name="loading" />
            {t('common.help.loading')}
          </p>
        )}
        {state.status === 'failed' && (
          <p className="pw-help-panel__status">{t('common.help.failed')}</p>
        )}
        {state.status === 'ready' && !article && (
          <div className="pw-help-panel__status">
            <p>{t('common.help.missing')}</p>
            {adapter.indexPath ? (
              <Link to={adapter.indexPath()} onClick={close}>
                {t('common.help.allArticles')}
              </Link>
            ) : (
              <HelpAnchor
                link={{
                  href: adapter.resourceUrl(HELP_INDEX_RESOURCE, 'index.html'),
                  newTab: true,
                }}
              >
                {t('common.help.allArticles')}
              </HelpAnchor>
            )}
          </div>
        )}
        {article && (
          <article className="pw-help-article" data-help-slug={article.slug}>
            <h3 className="pw-help-article__title">{article.title}</h3>
            <ol className="pw-help-article__steps">
              {article.steps.map(item => (
                <HelpStepItem
                  key={item.number}
                  article={article}
                  number={item.number}
                  current={item.number === step}
                />
              ))}
            </ol>
            <p className="pw-help-article__links">
              {adapter.articlePath ? (
                <Link to={adapter.articlePath(article.slug)} onClick={close}>
                  <Icon name="article" size="sm" />
                  {t('common.help.openArticle')}
                </Link>
              ) : (
                <HelpAnchor
                  link={{
                    href: adapter.resourceUrl(article.resource, article.page),
                    newTab: true,
                  }}
                >
                  <Icon name="article" size="sm" />
                  {t('common.help.openArticle')}
                </HelpAnchor>
              )}
            </p>
            {nextArticle && (
              <LinkButton
                icon="chevron"
                iconPosition="end"
                label={t('common.help.readNext', { title: nextArticle.title })}
                onClick={() => help.open({ slug: nextArticle.slug })}
              />
            )}
          </article>
        )}
      </div>
    </aside>
  );
}

function HelpStepItem({
  article,
  number,
  current,
}: {
  article: HelpArticle;
  number: number;
  current: boolean;
}) {
  const { t } = useI18n();
  const { adapter } = useHelp();
  const ref = useRef<HTMLLIElement>(null);
  const item = article.steps.find(s => s.number === number);

  useEffect(() => {
    if (current) ref.current?.scrollIntoView?.({ block: 'nearest' });
  }, [current]);

  if (!item) return null;
  return (
    <li
      ref={ref}
      className={cx(
        'pw-help-article__step',
        current && 'pw-help-article__step--current'
      )}
      aria-current={current ? 'step' : undefined}
    >
      <h4 className="pw-help-article__step-title">
        <span className="pw-help-article__step-number">
          {t('common.help.stepNumber', { number: item.number })}
        </span>
        <span>{item.title}</span>
      </h4>
      <p>{item.instruction}</p>
      {item.image && (
        <img
          src={adapter.resourceUrl(article.resource, item.image)}
          alt={item.alt ?? ''}
          className="pw-help-article__image"
          loading="lazy"
        />
      )}
      {item.link && (
        <HelpAnchor
          link={adapter.link(item.link)}
          className="pw-help-article__link"
        >
          <Icon name="link" size="sm" />
          {item.linkLabel ?? item.link}
        </HelpAnchor>
      )}
    </li>
  );
}

/** A help link. Org pages and outside sites open in a new tab, and say so. */
function HelpAnchor({
  link,
  className,
  children,
}: {
  link: ResolvedHelpLink;
  className?: string;
  children: ReactNode;
}) {
  const { t } = useI18n();
  if (!link.newTab) {
    return (
      <a href={link.href} className={className}>
        {children}
      </a>
    );
  }
  return (
    <a
      href={link.href}
      className={className}
      target="_blank"
      rel="noopener noreferrer"
    >
      {children}
      <VisuallyHidden>{t('common.help.newTab')}</VisuallyHidden>
    </a>
  );
}
