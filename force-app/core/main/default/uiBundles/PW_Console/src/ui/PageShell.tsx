import { useEffect, useRef, type ReactNode } from 'react';
import { Link, NavLink, useLocation } from 'react-router';
import { useI18n } from '@/i18n';
import { Button } from './Button';
import { cx } from './cx';
import { HelpPanel } from './help/HelpPanel';
import { useHelp } from './help/HelpProvider';
import { Icon, type IconName } from './Icon';

export interface ShellNavItem {
  to: string;
  label: string;
  icon: IconName;
  /** Match the path exactly (for Home). */
  end?: boolean;
}

export interface PageShellProps {
  appName: string;
  /** The product brand shown above the app name. */
  productName?: string;
  nav: ShellNavItem[];
  /**
   * Keys to look up in the help index for the route on screen, for example
   * the Console's org path plus "#/shifts/new".
   */
  screenKeys: (pathname: string) => string[];
  children: ReactNode;
}

/**
 * The frame around every Console page: skip link, header with the main menu
 * and Help, the page, and the help panel beside it.
 */
export function PageShell({
  appName,
  productName,
  nav,
  screenKeys,
  children,
}: PageShellProps) {
  const { t, locale } = useI18n();
  const help = useHelp();
  const mainRef = useRef<HTMLElement>(null);
  const location = useLocation();
  const firstRender = useRef(true);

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
          <ul>
            {nav.map(item => (
              <li key={item.to}>
                <NavLink
                  to={item.to}
                  end={item.end}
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
        </nav>
        <Button
          icon="help"
          label={t('common.shell.help.open')}
          aria-expanded={help.isOpen}
          onClick={() =>
            help.isOpen
              ? help.close()
              : help.openForScreen(screenKeys(location.pathname))
          }
        />
      </header>
      <div className={cx('pw-body', help.isOpen && 'pw-body--with-help')}>
        <main id="pw-main" ref={mainRef} tabIndex={-1} className="pw-main">
          {children}
        </main>
        <HelpPanel />
      </div>
    </div>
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
