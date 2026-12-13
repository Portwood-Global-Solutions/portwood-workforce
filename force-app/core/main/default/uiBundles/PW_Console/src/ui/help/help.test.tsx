import type { ReactElement } from 'react';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { HelpLink } from './HelpLink';
import { HelpPanel } from './HelpPanel';
import { usePageHelp, useHelp } from './HelpProvider';
import {
  createBundledHelpAdapter,
  createMockHelpAdapter,
  findScreenHelp,
  getArticle,
  resolveHelpLink,
} from './helpIndex';
import type { HelpAdapter, HelpIndex } from './types';

const index: HelpIndex = {
  version: 1,
  articles: {
    'new-shift-schedule': {
      title: 'Make a shift schedule',
      resource: 'PW_Help_new_shift_schedule',
      page: 'article.html',
      next: 'invite-volunteers',
      steps: [
        {
          number: 1,
          title: 'Open the wizard',
          instruction: 'Go to the Console.',
          link: '/app/c__PW_Console#/demo/new-shift-schedule',
          linkLabel: 'New shift schedule',
        },
        {
          number: 2,
          title: 'Pick the program',
          instruction: 'Choose who runs it.',
          image: 'images/new-shift-schedule/step-02.png',
          alt: 'The program list',
        },
        {
          number: 3,
          title: 'Check setup',
          instruction: 'Look at Setup.',
          link: '{{org}}/lightning/setup/SetupOneHome/home',
          linkLabel: 'Setup',
        },
      ],
    },
    'invite-volunteers': {
      title: 'Invite volunteers',
      resource: 'PW_Help_invite_volunteers',
      page: 'article.html',
      next: 'index',
      steps: [{ number: 1, title: 'Share the link', instruction: 'Copy it.' }],
    },
  },
  screens: {
    '/app/c__PW_Console#/demo/new-shift-schedule': [
      { slug: 'new-shift-schedule', step: 1 },
    ],
  },
};

function Opener({ keys }: { keys: string[] }) {
  const help = useHelp();
  return (
    <button type="button" onClick={() => help.openForScreen(keys)}>
      Open screen help
    </button>
  );
}

function PageWithHelp() {
  usePageHelp('invite-volunteers');
  return <Opener keys={['/nowhere']} />;
}

function renderHelp(
  ui: ReactElement,
  adapter: HelpAdapter = createMockHelpAdapter(index)
) {
  return renderWithProviders(
    <>
      {ui}
      <HelpPanel />
    </>,
    { helpAdapter: adapter }
  );
}

describe('help index', () => {
  it('finds articles and the step for a screen', () => {
    expect(getArticle(index, 'new-shift-schedule')?.slug).toBe(
      'new-shift-schedule'
    );
    expect(getArticle(index, 'nope')).toBeNull();
    expect(
      findScreenHelp(index, [
        '#/x',
        '/app/c__PW_Console#/demo/new-shift-schedule',
      ])
    ).toEqual({ slug: 'new-shift-schedule', step: 1 });
    expect(findScreenHelp(index, ['#/x'])).toBeNull();
  });

  it('keeps Console links here and sends org and outside links to a new tab', () => {
    const org = { orgUrl: 'https://acme.lightning.force.com/' };
    expect(resolveHelpLink('/app/c__PW_Console#/x', org)).toEqual({
      href: '/app/c__PW_Console#/x',
      newTab: false,
    });
    expect(resolveHelpLink('{{org}}/app/c__PW_Console#/x', org)).toEqual({
      href: '/app/c__PW_Console#/x',
      newTab: false,
    });
    expect(resolveHelpLink('{{org}}/lightning/setup/Home', org)).toEqual({
      href: 'https://acme.lightning.force.com/lightning/setup/Home',
      newTab: true,
    });
    expect(resolveHelpLink('/lightning/o/Contact/list', org).href).toBe(
      'https://acme.lightning.force.com/lightning/o/Contact/list'
    );
    expect(resolveHelpLink('https://example.org/a', org)).toEqual({
      href: 'https://example.org/a',
      newTab: true,
    });
    expect(resolveHelpLink('article.html')).toEqual({
      href: 'article.html',
      newTab: true,
    });
    expect(resolveHelpLink('/lightning/page/home')).toEqual({
      href: '/lightning/page/home',
      newTab: true,
    });
  });

  it('serves pictures from the static resources', async () => {
    const adapter = createBundledHelpAdapter(index, {
      resourceBase: '/resource/',
    });
    expect(adapter.resourceUrl('PW_Help_x', '/images/a.png')).toBe(
      '/resource/PW_Help_x/images/a.png'
    );
    expect(await adapter.loadIndex()).toBe(index);
  });
});

describe('help panel', () => {
  it('opens the article step for a wizard step, and closes back to where you were', async () => {
    const user = userEvent.setup();
    renderHelp(<HelpLink slug="new-shift-schedule" step={2} />);
    const link = screen.getByRole('button', { name: 'How to do this step' });
    await user.click(link);
    const panel = await screen.findByRole('complementary', { name: 'Help' });
    await waitFor(() =>
      expect(within(panel).getByRole('heading', { level: 2 })).toHaveFocus()
    );
    expect(link).toHaveAttribute('aria-expanded', 'true');
    expect(
      await within(panel).findByRole('heading', {
        level: 3,
        name: 'Make a shift schedule',
      })
    ).toBeInTheDocument();
    const current = within(panel)
      .getAllByRole('listitem')
      .find(item => item.getAttribute('aria-current') === 'step');
    expect(current).toHaveTextContent('Pick the program');
    expect(
      within(panel).getByRole('img', { name: 'The program list' })
    ).toHaveAttribute(
      'src',
      '/resource/PW_Help_new_shift_schedule/images/new-shift-schedule/step-02.png'
    );
    expect(
      within(panel).getByRole('link', { name: 'New shift schedule' })
    ).not.toHaveAttribute('target');
    const setup = within(panel).getByRole('link', { name: /Setup/ });
    expect(setup).toHaveAttribute(
      'href',
      'https://org.example/lightning/setup/SetupOneHome/home'
    );
    expect(setup).toHaveAttribute('target', '_blank');
    expect(setup).toHaveTextContent('(opens a new tab)');
    expect(
      within(panel).getByRole('link', { name: /Open the full help page/ })
    ).toHaveAttribute(
      'href',
      '/resource/PW_Help_new_shift_schedule/article.html'
    );
    await expectNoAxeViolations(panel);
    await user.keyboard('{Escape}');
    await waitFor(() =>
      expect(screen.queryByRole('complementary')).not.toBeInTheDocument()
    );
    expect(link).toHaveFocus();
  });

  it('opens the next article', async () => {
    const user = userEvent.setup();
    renderHelp(<HelpLink slug="new-shift-schedule" />);
    await user.click(
      screen.getByRole('button', { name: 'How to do this step' })
    );
    await user.click(
      await screen.findByRole('button', { name: /Invite volunteers/ })
    );
    expect(
      await screen.findByRole('heading', {
        level: 3,
        name: 'Invite volunteers',
      })
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: /Read next/ })
    ).not.toBeInTheDocument();
  });

  it('looks up the screen on view, and lets a page name its own article', async () => {
    const user = userEvent.setup();
    const { unmount } = renderHelp(
      <Opener keys={['/app/c__PW_Console#/demo/new-shift-schedule']} />
    );
    await user.click(screen.getByRole('button', { name: 'Open screen help' }));
    expect(
      await screen.findByRole('heading', {
        level: 3,
        name: 'Make a shift schedule',
      })
    ).toBeInTheDocument();
    unmount();
    renderHelp(<PageWithHelp />);
    await user.click(screen.getByRole('button', { name: 'Open screen help' }));
    expect(
      await screen.findByRole('heading', {
        level: 3,
        name: 'Invite volunteers',
      })
    ).toBeInTheDocument();
  });

  it('says when there is no article, and links to all of them', async () => {
    const user = userEvent.setup();
    renderHelp(<Opener keys={['#/unknown']} />);
    await user.click(screen.getByRole('button', { name: 'Open screen help' }));
    expect(
      await screen.findByText('There is no help page for this yet.')
    ).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: /See all help pages/ })
    ).toHaveAttribute('href', '/resource/PW_Help/index.html');
    await user.click(screen.getByRole('button', { name: 'Close help' }));
    expect(screen.queryByRole('complementary')).not.toBeInTheDocument();
  });

  it('says when help cannot load', async () => {
    const user = userEvent.setup();
    const broken: HelpAdapter = {
      ...createMockHelpAdapter(index),
      loadIndex: () => Promise.reject(new Error('down')),
    };
    renderHelp(<HelpLink slug="new-shift-schedule" />, broken);
    await user.click(
      screen.getByRole('button', { name: 'How to do this step' })
    );
    expect(await screen.findByText(/could not open help/)).toBeInTheDocument();
  });
});
