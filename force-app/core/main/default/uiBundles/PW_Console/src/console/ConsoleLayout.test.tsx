import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { renderRoutes } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createConsoleRoutes } from '@/routes';
import type { ConsoleScreenRoute } from './navigation';

const screens: ConsoleScreenRoute[] = [
  {
    path: 'events/new',
    element: null,
    menu: {
      section: 'events',
      labelKey: 'common.shell.help.title',
      icon: 'calendar',
    },
  },
  {
    path: 'programs/new',
    element: null,
    menu: {
      section: 'shifts',
      labelKey: 'common.demo.shift.title',
      icon: 'add',
    },
  },
  {
    path: 'events',
    element: null,
    menu: { section: 'events', labelKey: 'events.list.title', icon: 'list' },
  },
  { path: 'not-in-menu', element: null },
];

describe('ConsoleLayout', () => {
  it('lists Home, then one tab per section, with words and an icon', () => {
    renderRoutes(createConsoleRoutes(screens));
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    const links = within(menu).getAllByRole('link');
    expect(links.map(link => link.textContent)).toEqual([
      'Home',
      'Shifts',
      'Events',
    ]);
    expect(links[2]).toHaveAttribute('href', '/events');
    for (const link of links) {
      expect(link.querySelector('[data-pw-icon]')).not.toBeNull();
      expect(link.textContent?.trim()).not.toBe('');
    }
  });

  it('works by keyboard alone with no axe violations', async () => {
    const user = userEvent.setup();
    renderRoutes(createConsoleRoutes(screens));
    await user.tab();
    expect(screen.getByText('Skip to main content')).toHaveFocus();
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    const reached: string[] = [];
    for (let i = 0; i < 8; i += 1) {
      await user.tab();
      const active = document.activeElement;
      if (active && menu.contains(active)) {
        reached.push(active.textContent ?? '');
      }
    }
    expect(reached).toEqual(['Home', 'Shifts', 'Events']);
    await expectNoAxeViolations();
  });

  it("shows the section's pages under the menu, with only the page on screen lit", () => {
    renderRoutes(createConsoleRoutes(screens), { route: '/events/new' });
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    expect(within(menu).getByRole('link', { name: 'Events' })).toHaveClass(
      'pw-tab--active'
    );
    const pages = screen.getByRole('navigation', { name: 'Events pages' });
    const links = within(pages).getAllByRole('link');
    expect(links.map(link => link.textContent)).toEqual(['Events', 'Help']);
    expect(links[0]).not.toHaveClass('pw-nav-link--active');
    expect(links[1]).toHaveClass('pw-nav-link--active');
  });

  it('opens every page by section from the Menu button, and closes on a new page', async () => {
    const user = userEvent.setup();
    renderRoutes(createConsoleRoutes(screens));
    const button = screen.getByRole('button', { name: 'Menu' });
    expect(button).toHaveAttribute('aria-expanded', 'false');
    await user.click(button);
    expect(screen.getByRole('button', { name: 'Close menu' })).toHaveAttribute(
      'aria-expanded',
      'true'
    );
    const menus = screen.getAllByRole('navigation', { name: 'Main menu' });
    const phone = menus[menus.length - 1]!;
    expect(
      within(phone)
        .getAllByRole('heading', { level: 2 })
        .map(h => h.textContent)
    ).toEqual(['Shifts', 'Events']);
    await user.click(within(phone).getByRole('link', { name: 'Help' }));
    await waitFor(() =>
      expect(screen.getByRole('button', { name: 'Menu' })).toHaveAttribute(
        'aria-expanded',
        'false'
      )
    );
    await expectNoAxeViolations();
  });
});
