import { describe, expect, it } from 'vitest';
import {
  buildMenu,
  canOpen,
  collectPageRoutes,
  discoverPageRoutes,
  routeTo,
  type PortalPageRoute,
} from './navigation';

const page = (
  path: string,
  access?: PortalPageRoute['access'],
  order?: number
): PortalPageRoute => ({
  path,
  element: null,
  access,
  menu: { labelKey: 'portal.shell.menu.home', icon: 'home', order },
});

const PAGES = [
  page('my-hours', 'signedIn', 20),
  page('opportunities', 'public', 10),
  page('lead-tools', 'lead', 30),
  page('events', 'public', 10),
  { path: 'hidden', element: null, access: 'public' as const },
];

describe('portal navigation', () => {
  it('collects route and routes exports, sorted by file', () => {
    const one = page('b');
    const two = page('a');
    const three = page('c');
    expect(
      collectPageRoutes({
        './screens/z/route.tsx': { route: one },
        './screens/a/route.tsx': { routes: [two, three] },
        './screens/m/route.tsx': {},
      })
    ).toEqual([two, three, one]);
  });

  it('opens public pages for anyone and others only when allowed', () => {
    const out = { signedIn: false, lead: false };
    const volunteer = { signedIn: true, lead: false };
    const lead = { signedIn: true, lead: true };
    expect(canOpen(page('x', 'public'), out)).toBe(true);
    expect(canOpen(page('x'), out)).toBe(false);
    expect(canOpen(page('x'), volunteer)).toBe(true);
    expect(canOpen(page('x', 'lead'), volunteer)).toBe(false);
    expect(canOpen(page('x', 'lead'), lead)).toBe(true);
    expect(canOpen(page('x', 'lead'), { signedIn: false, lead: true })).toBe(
      false
    );
  });

  it('shows a signed-out person only public pages, by order then path', () => {
    expect(
      buildMenu(PAGES, { signedIn: false, lead: false }).map(item => item.to)
    ).toEqual(['/events', '/opportunities']);
  });

  it('adds signed-in pages for a volunteer and lead tools for a lead', () => {
    expect(
      buildMenu(PAGES, { signedIn: true, lead: false }).map(item => item.to)
    ).toEqual(['/events', '/opportunities', '/my-hours']);
    expect(
      buildMenu(PAGES, { signedIn: true, lead: true }).map(item => item.to)
    ).toEqual(['/events', '/opportunities', '/my-hours', '/lead-tools']);
  });

  it('puts a page with no order after ordered pages', () => {
    expect(
      buildMenu([page('b'), page('a', undefined, 5)], {
        signedIn: true,
        lead: false,
      }).map(item => item.to)
    ).toEqual(['/a', '/b']);
  });

  it('normalizes paths', () => {
    expect(routeTo('shifts')).toBe('/shifts');
    expect(routeTo('/shifts')).toBe('/shifts');
  });

  it('finds the page folders in this build', () => {
    expect(Array.isArray(discoverPageRoutes())).toBe(true);
  });
});
