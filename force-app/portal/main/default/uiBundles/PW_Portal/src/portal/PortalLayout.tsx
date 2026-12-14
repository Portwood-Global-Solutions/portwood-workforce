import {
  createContext,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import { PwApiError, type OutputOf } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n } from '@/i18n';
import { Button, Icon, Notice } from '@/ui';
import { buildMenu, routeTo, usePortalPages, type Viewer } from './navigation';
import './PortalLayout.css';
import { SIGN_IN_PATH, useSession } from './session';

export type PortalBranding = OutputOf<'Setup.getPortalBranding'>;
export type WhoAmI = OutputOf<'PortalIdentity.whoAmI'>;

/** Who is signed in, as the shell found out from PortalIdentity.whoAmI. */
export type PortalViewer =
  | { status: 'signedOut' }
  | { status: 'checking' }
  | { status: 'signedIn'; who: WhoAmI };

const ViewerContext = createContext<PortalViewer>({ status: 'signedOut' });

/** The signed-in volunteer, for pages that greet or filter by them. */
export function usePortalViewer(): PortalViewer {
  return useContext(ViewerContext);
}

/** The guard's and the menu's view of a PortalViewer. */
export function toViewer(viewer: PortalViewer): Viewer {
  return viewer.status === 'signedIn'
    ? { signedIn: true, lead: viewer.who.lead === true }
    : { signedIn: false, lead: false };
}

const HEX = /^#[0-9a-f]{6}$/i;

function luminance(hex: string): number {
  const channel = (start: number) => {
    const value = parseInt(hex.slice(start, start + 2), 16) / 255;
    return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5);
}

/** Black or white, whichever reads better on the color (WCAG contrast). */
export function textOn(hex: string): '#000000' | '#FFFFFF' {
  const lum = luminance(hex);
  return (lum + 0.05) / 0.05 >= 1.05 / (lum + 0.05) ? '#000000' : '#FFFFFF';
}

/**
 * Sets the org's brand color on the page, as the only brandable tokens
 * (src/styles/theme.json). A value that is not a #RRGGBB color is ignored.
 */
export function applyBranding(
  branding: Pick<PortalBranding, 'primaryColor'>,
  root: HTMLElement = document.documentElement
): void {
  const color = branding.primaryColor;
  if (!color || !HEX.test(color)) return;
  root.style.setProperty('--pw-color-brand-accent', color);
  root.style.setProperty('--pw-color-brand-on-accent', textOn(color));
}

/**
 * The logo, only from the site itself: a path such as /volunteer/sfsites/...
 * The portal loads nothing from any other host.
 */
export function siteLogo(url: string | null | undefined): string | null {
  return url && url.startsWith('/') && !url.startsWith('//') ? url : null;
}

/** The header, the menu, and the page. Every portal page renders inside it. */
export function PortalLayout({ children }: { children?: ReactNode }) {
  const { t } = useI18n();
  const client = usePortalClient();
  const store = useSessionStore();
  const session = useSession(store);
  const pages = usePortalPages();
  const navigate = useNavigate();
  const location = useLocation();
  const [branding, setBranding] = useState<PortalBranding | null>(null);
  // The last whoAmI answer and the session it was for.
  const [answer, setAnswer] = useState<{ session: string; who: WhoAmI } | null>(
    null
  );
  // The page the menu was opened on; moving to a new page closes it.
  const [menuOpenOn, setMenuOpenOn] = useState<string | null>(null);
  const menuOpen = menuOpenOn === location.pathname;
  // The label key of the org's last refusal of whoAmI. It outlives the
  // session, which a refusal clears (ApiProvider), so the reason stays shown.
  const [refusal, setRefusal] = useState<string | null>(null);
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  useEffect(() => {
    let live = true;
    client.setup
      .getPortalBranding()
      .then(answer => {
        if (!live) return;
        setBranding(answer);
        applyBranding(answer);
      })
      .catch(() => undefined);
    return () => {
      live = false;
    };
  }, [client]);

  useEffect(() => {
    if (!session) return;
    let live = true;
    client.portalIdentity
      .whoAmI()
      .then(who => {
        if (!live) return;
        setRefusal(null);
        setAnswer({ session, who });
      })
      .catch((error: unknown) => {
        if (!mounted.current) return;
        setRefusal(
          error instanceof PwApiError ? error.labelKey : 'PW_Error_Unexpected'
        );
      });
    return () => {
      live = false;
    };
  }, [client, session]);

  const viewer: PortalViewer = !session
    ? { status: 'signedOut' }
    : answer?.session === session
      ? { status: 'signedIn', who: answer.who }
      : { status: 'checking' };

  // Sign out ends the session on the org, even when the org cannot be reached
  // forgets it in this tab, and goes home. The session is forgotten once home
  // is on screen, so the page being left never sends the person to Sign in.
  const leaving = useRef(false);
  useEffect(() => {
    if (leaving.current && location.pathname === '/') {
      leaving.current = false;
      store.clear();
    }
  }, [location.pathname, store]);
  const signOut = () => {
    setRefusal(null);
    void client.portalIdentity
      .signOut()
      .catch(() => undefined)
      .then(() => {
        if (location.pathname === '/') {
          store.clear();
        } else {
          leaving.current = true;
          return navigate('/');
        }
      });
  };

  const org = branding?.organizationName ?? t('common.app.product');
  const logo = siteLogo(branding?.logoUrl);
  const menu = buildMenu(pages, toViewer(viewer));
  // Sign in shows only when this build has a Sign in page (IDN-004), so the
  // link never opens "We can't find that page".
  const hasSignIn = pages.some(page => routeTo(page.path) === SIGN_IN_PATH);
  const refusalKey = refusal
    ? (keyByCustomLabel[refusal] ?? 'common.error.generic')
    : null;

  return (
    <ViewerContext.Provider value={viewer}>
      <div className="pw-portal">
        <a className="pw-skip-link" href="#pw-main">
          {t('common.shell.skipToContent')}
        </a>
        <header className="pw-portal__header">
          <Link
            to="/"
            className="pw-portal__brand"
            aria-label={t('portal.shell.home.link', { org })}
          >
            {logo ? (
              <img src={logo} alt="" className="pw-portal__logo" />
            ) : null}
            <span>{org}</span>
          </Link>
          {viewer.status === 'signedIn' && viewer.who.firstName ? (
            <span className="pw-portal__hello">
              {t('portal.shell.hello', { name: viewer.who.firstName })}
            </span>
          ) : null}
          <button
            type="button"
            className="pw-portal__menu-toggle"
            aria-expanded={menuOpen}
            aria-controls="pw-portal-menu"
            onClick={() => setMenuOpenOn(menuOpen ? null : location.pathname)}
          >
            <Icon name="list" />
            <span>{t('portal.shell.menu.toggle')}</span>
          </button>
          <nav
            id="pw-portal-menu"
            aria-label={t('portal.shell.menu.label')}
            className="pw-portal__menu"
            data-open={menuOpen}
          >
            <ul>
              <li>
                <NavLink to="/" end>
                  <Icon name="home" />
                  <span>{t('portal.shell.menu.home')}</span>
                </NavLink>
              </li>
              {menu.map(item => (
                <li key={item.to}>
                  <NavLink to={item.to}>
                    <Icon name={item.icon} />
                    <span>{t(item.labelKey)}</span>
                  </NavLink>
                </li>
              ))}
              {viewer.status === 'signedIn' ? (
                <li>
                  <Button
                    variant="plain"
                    icon="back"
                    label={t('portal.shell.signOut')}
                    onClick={signOut}
                  />
                </li>
              ) : hasSignIn ? (
                <li>
                  <NavLink to={SIGN_IN_PATH}>
                    <Icon name="link" />
                    <span>{t('portal.shell.signIn')}</span>
                  </NavLink>
                </li>
              ) : null}
            </ul>
          </nav>
        </header>
        <main id="pw-main" className="pw-portal__main" tabIndex={-1}>
          {refusalKey ? (
            <Notice tone="danger" role="alert">
              {t(refusalKey)}
            </Notice>
          ) : null}
          {children ?? <Outlet />}
        </main>
      </div>
    </ViewerContext.Provider>
  );
}
