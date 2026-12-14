import { describe, expect, it } from 'vitest';
import {
  buildMenu,
  collectScreenRoutes,
  discoverScreenRoutes,
  draftLink,
  MENU_SECTION_LABELS,
  MENU_SECTIONS,
  menuBySection,
  routeTo,
  type ConsoleScreenRoute,
} from './navigation';

const event: ConsoleScreenRoute = {
  path: 'events/new',
  element: null,
  menu: { section: 'events', labelKey: 'common.home.title', icon: 'calendar' },
  wizardIds: ['event-wizard'],
};
const program: ConsoleScreenRoute = {
  path: 'programs/new',
  element: null,
  menu: {
    section: 'shifts',
    labelKey: 'common.home.title',
    icon: 'add',
    order: 10,
  },
  wizardIds: ['program-wizard'],
};
const schedule: ConsoleScreenRoute = {
  path: '/schedules/new',
  element: null,
  menu: { section: 'shifts', labelKey: 'common.home.title', icon: 'repeat' },
};
const hidden: ConsoleScreenRoute = { path: 'hidden', element: null };

describe('Console navigation', () => {
  it('reads route and routes from every screen folder, in path order', () => {
    const found = collectScreenRoutes({
      '../screens/b/route.tsx': { routes: [schedule, hidden] },
      '../screens/a/route.tsx': { route: program },
      '../screens/c/route.tsx': {},
    });
    expect(found).toEqual([program, schedule, hidden]);
  });

  it('builds the menu by section, then order, leaving out screens with no entry', () => {
    const menu = buildMenu([event, schedule, hidden, program]);
    expect(menu.map(item => item.to)).toEqual([
      '/programs/new',
      '/schedules/new',
      '/events/new',
    ]);
    expect(menu[0]).toEqual({
      to: '/programs/new',
      section: 'shifts',
      labelKey: 'common.home.title',
      icon: 'add',
    });
  });

  it('groups the menu by section and drops empty sections', () => {
    const groups = menuBySection(buildMenu([event, program, schedule]));
    expect(groups.map(group => group.section)).toEqual(['shifts', 'events']);
    expect(groups[0]?.items).toHaveLength(2);
  });

  it('names every section from the catalog', () => {
    for (const section of MENU_SECTIONS) {
      expect(MENU_SECTION_LABELS[section]).toBe(
        `console.menu.section.${section}`
      );
    }
  });

  it('opens a draft on the screen that runs its wizard', () => {
    const screens = [event, program];
    expect(draftLink(screens, 'program-wizard', 'a0X 1')).toBe(
      '/programs/new?draft=a0X%201'
    );
    expect(draftLink(screens, 'no-such-wizard', 'a0X')).toBeNull();
    expect(routeTo('x')).toBe('/x');
    expect(routeTo('/x')).toBe('/x');
  });

  it('finds the screen folders in the build', () => {
    const screens = discoverScreenRoutes();
    expect(Array.isArray(screens)).toBe(true);
    for (const screen of screens) {
      expect(screen.path).not.toBe('');
    }
  });
});
