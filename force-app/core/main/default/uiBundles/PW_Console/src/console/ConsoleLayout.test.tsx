import { screen, within } from '@testing-library/react';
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
  { path: 'not-in-menu', element: null },
];

describe('ConsoleLayout', () => {
  it('lists Home, then each menu entry by section, with words and an icon', () => {
    renderRoutes(createConsoleRoutes(screens));
    const menu = screen.getByRole('navigation', { name: 'Main menu' });
    const links = within(menu).getAllByRole('link');
    expect(links.map(link => link.textContent)).toEqual([
      'Home',
      'New shift schedule',
      'Help',
    ]);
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
    expect(reached).toEqual(['Home', 'New shift schedule', 'Help']);
    await expectNoAxeViolations();
  });
});
