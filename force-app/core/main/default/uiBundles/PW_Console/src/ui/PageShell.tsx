import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { Link, NavLink, useLocation } from 'react-router';
import { useI18n } from '@/i18n';
import { Button } from './Button';
import { cx } from './cx';
import { HelpPanel } from './help/HelpPanel';
import { useHelp } from './help/HelpProvider';
import type { HelpTarget } from './help/types';
import { Icon, type IconName } from './Icon';

export interface ShellNavItem {
  to: string;
  label: string;
  icon: IconName;
  /** Match the path exactly (for Home). */
  end?: boolean;
}

/** A section of the menu: one tab, and a row of its pages under the header. */
export interface ShellNavGroup {
  id: string;
  label: string;
  icon: IconName;
  items: ShellNavItem[];
}

export type ShellNavEntry = ShellNavItem | ShellNavGroup;

function isGroup(entry: ShellNavEntry): entry is ShellNavGroup {
  return 'items' in entry;
}

/** True when the path is the item's page or a page under it. */
export function pathMatches(item: ShellNavItem, pathname: string): boolean {
  if (pathname === item.to) return true;
  return !item.end && pathname.startsWith(`${item.to.replace(/\/+$/, '')}/`);
}

/** The menu section the page on screen belongs to, if any. */
export function activeGroup(
  nav: ShellNavEntry[],
  pathname: string
): ShellNavGroup | null {
  return (
    nav
      .filter(isGroup)
      .find(group => group.items.some(item => pathMatches(item, pathname))) ??
    null
  );
}

export interface PageShellProps {
  appName: string;
  /** The product brand shown above the app name. */
  productName?: string;
  /** Home and single pages as tabs; sections as a tab with a row of pages. */
  nav: ShellNavEntry[];
  /**
   * Keys to look up in the help index for the route on screen, for example
   * the Console's org path plus "#/shifts/new".
   */
  screenKeys: (pathname: string) => string[];
  /** The article a route names for itself (its route.tsx), used when the page names none. */
  routeHelp?: (pathname: string) => HelpTarget | null;
  children: ReactNode;
}

/**
 * The frame around every Console page: skip link, header with the main menu
 * (tabs on wide screens, a Menu button on phones) and Help, the section's
 * pages, the page, and the help panel beside it.
 */
export function PageShell({
  appName,
  productName,
  nav,
  screenKeys,
  routeHelp,
  children,
}: PageShellProps) {
  const { t, locale } = useI18n();
  const help = useHelp();
  const mainRef = useRef<HTMLElement>(null);
  const location = useLocation();
  const firstRender = useRef(true);
  const menuId = useId();
  // The page the phone menu was opened on; moving to a new page closes it.
  const [menuOpenOn, setMenuOpenOn] = useState<string | null>(null);
  const menuOpen = menuOpenOn === location.pathname;
  const section = activeGroup(nav, location.pathname);

  // After a route change, move focus to the new page's heading so screen
  // reader and keyboard users start at the top of the new page.
  useEffect(() => {
    if (firstRender.current) {
      firstRender.current = false;
      return;
    }
    const heading = mainRef.current?.querySelector<HTMLElement>('h1');
    heading?.focus();
  }, [location.pathname]);

  const focusMain = () => {
    const heading = mainRef.current?.querySelector<HTMLElement>('h1');
    (heading ?? mainRef.current)?.focus();
  };

  const openHelp = () => {
    if (help.isOpen) {
      help.close();
      return;
    }
    const own = help.pageTarget ?? routeHelp?.(location.pathname) ?? null;
    if (own) help.open(own);
    else help.openForScreen(screenKeys(location.pathname));
  };

  return (
    <div className="pw-app" lang={locale}>
      <a
        className="pw-skip-link"
        href="#pw-main"
        onClick={event => {
          event.preventDefault();
          focusMain();
        }}
      >
        {t('common.shell.skipToContent')}
      </a>
      <header className="pw-header">
        <Link to="/" className="pw-header__brand">
          <Icon name="people" size="lg" />
          <span className="pw-header__names">
            {productName && (
              <span className="pw-header__product">{productName}</span>
            )}
            <span className="pw-header__app">{appName}</span>
          </span>
        </Link>
        <nav
          className="pw-header__nav"
          aria-label={t('common.shell.nav.label')}
        >
          <ul className="pw-tabs">
            {nav.map(entry => (
              <li key={isGroup(entry) ? entry.id : entry.to}>
                <ShellTab
                  entry={entry}
                  active={
                    isGroup(entry)
                      ? entry === section
                      : pathMatches(entry, location.pathname)
                  }
                />
              </li>
            ))}
          </ul>
        </nav>
        <div className="pw-header__tools">
          <Button
            className="pw-header__menu-button"
            icon={menuOpen ? 'close' : 'menu'}
            label={t(
              menuOpen ? 'common.shell.menu.close' : 'common.shell.menu.open'
            )}
            aria-expanded={menuOpen}
            aria-controls={menuId}
            onClick={() => setMenuOpenOn(menuOpen ? null : location.pathname)}
          />
          <Button
            icon="help"
            label={t('common.shell.help.open')}
            aria-expanded={help.isOpen}
            onClick={openHelp}
          />
        </div>
      </header>
      {menuOpen && (
        <nav
          id={menuId}
          className="pw-phone-menu"
          aria-label={t('common.shell.nav.label')}
        >
          {nav.map(entry =>
            isGroup(entry) ? (
              <section key={entry.id} className="pw-phone-menu__group">
                <h2 className="pw-phone-menu__heading">
                  <Icon name={entry.icon} size="sm" />
                  {entry.label}
                </h2>
                <ShellLinks items={entry.items} />
              </section>
            ) : (
              <ShellLinks key={entry.to} items={[entry]} />
            )
          )}
        </nav>
      )}
      {section && section.items.length > 1 && (
        <nav
          className="pw-subnav"
          aria-label={t('common.shell.subnav.label', {
            section: section.label,
          })}
        >
          <ShellLinks items={section.items} />
        </nav>
      )}
      <div className={cx('pw-body', help.isOpen && 'pw-body--with-help')}>
        <main id="pw-main" ref={mainRef} tabIndex={-1} className="pw-main">
          {children}
        </main>
        <HelpPanel />
      </div>
    </div>
  );
}

/** One tab: a page, or a section that opens its first page. */
function ShellTab({
  entry,
  active,
}: {
  entry: ShellNavEntry;
  active: boolean;
}) {
  const item = isGroup(entry) ? entry.items[0] : entry;
  if (!item) return null;
  return (
    <Link
      to={item.to}
      className={cx('pw-tab', active && 'pw-tab--active')}
      aria-current={active ? (isGroup(entry) ? 'true' : 'page') : undefined}
    >
      <Icon name={entry.icon} size="sm" />
      <span>{entry.label}</span>
    </Link>
  );
}

/** A list of page links; only the page on screen is lit. */
function ShellLinks({ items }: { items: ShellNavItem[] }) {
  return (
    <ul className="pw-nav-list">
      {items.map(item => (
        <li key={item.to}>
          <NavLink
            to={item.to}
            end
            className={({ isActive }) =>
              cx('pw-nav-link', isActive && 'pw-nav-link--active')
            }
          >
            <Icon name={item.icon} size="sm" />
            <span>{item.label}</span>
          </NavLink>
        </li>
      ))}
    </ul>
  );
}

export interface PageProps {
  title: string;
  /** A short line above the title, such as the section or the date. */
  eyebrow?: string;
  /** An icon in a tile beside the title. */
  icon?: IconName;
  intro?: string;
  /** Buttons beside the title, such as the blue button that starts a wizard. */
  actions?: ReactNode;
  children?: ReactNode;
  /** Narrow pages (wizards) keep lines short and easy to read. */
  width?: 'page' | 'measure';
}

/** One page: its h1, a line under it, and its content. */
export function Page({
  title,
  eyebrow,
  icon,
  intro,
  actions,
  children,
  width = 'page',
}: PageProps) {
  return (
    <div className={cx('pw-page', `pw-page--${width}`)}>
      <div className="pw-page__header">
        <div className="pw-page__heading">
          {icon && (
            <span className="pw-page__icon">
              <Icon name={icon} size="lg" />
            </span>
          )}
          <div>
            {eyebrow && <p className="pw-page__eyebrow">{eyebrow}</p>}
            <h1 className="pw-page__title" tabIndex={-1}>
              {title}
            </h1>
            {intro && <p className="pw-page__intro">{intro}</p>}
          </div>
        </div>
        {actions && <div className="pw-page__actions">{actions}</div>}
      </div>
      {children}
    </div>
  );
}
