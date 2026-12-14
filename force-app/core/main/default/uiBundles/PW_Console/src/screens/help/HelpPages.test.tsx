import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { renderRoutes } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { createBundledHelpAdapter, type HelpIndex } from '@/ui';
import { helpIndex } from '@/console/generated/helpIndex';
import { routes } from '@/routes';

const adapter = createBundledHelpAdapter(helpIndex as HelpIndex, {
  orgUrl: 'https://org.example',
  helpRoute: '/help',
});

describe('in-app help pages', () => {
  it('lists every article, each a link to its own page', async () => {
    renderRoutes(routes, { route: '/help', helpAdapter: adapter });
    const list = await screen.findByRole('list', { name: 'Help pages' });
    const links = within(list).getAllByRole('link');
    expect(links).toHaveLength(Object.keys(helpIndex.articles).length);
    expect(
      within(list).getByRole('link', { name: 'Check people in on the day' })
    ).toHaveAttribute('href', '/help/check-people-in-on-the-day');
    await expectNoAxeViolations();
  });

  it('shows each step of one article with its picture and its link', async () => {
    renderRoutes(routes, {
      route: '/help/check-people-in-on-the-day',
      helpAdapter: adapter,
    });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: 'Check people in on the day',
      })
    ).toBeInTheDocument();
    const article = helpIndex.articles['check-people-in-on-the-day'];
    expect(screen.getAllByRole('img')).toHaveLength(article?.steps.length ?? 0);
    expect(screen.getAllByRole('link', { name: 'Today' })[0]).toHaveAttribute(
      'href',
      '/app/c__PW_Console#/today'
    );
    expect(
      screen.getByRole('link', { name: 'Next: Manage shifts on the Calendar' })
    ).toHaveAttribute('href', '/help/manage-shifts-on-the-calendar');
    await expectNoAxeViolations();
  });

  it('says so when the article does not exist, with a way back', async () => {
    renderRoutes(routes, {
      route: '/help/no-such-article',
      helpAdapter: adapter,
    });
    expect(
      await screen.findByRole('heading', {
        level: 1,
        name: "We can't find that help page.",
      })
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'All help pages' })
    ).toHaveAttribute('href', '/help');
  });

  it('links the help panel to the in-app article, not a new tab', async () => {
    const user = userEvent.setup();
    renderRoutes(routes, { route: '/today', helpAdapter: adapter });
    await screen.findByRole('heading', { level: 1, name: 'Today' });
    await user.click(screen.getByRole('button', { name: 'Help' }));
    const open = await screen.findByRole('link', {
      name: 'Open the full help page',
    });
    expect(open).toHaveAttribute('href', '/help/check-people-in-on-the-day');
    expect(open).not.toHaveAttribute('target');
  });
});
