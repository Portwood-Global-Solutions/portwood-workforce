import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Outlet } from 'react-router';
import { describe, expect, it } from 'vitest';
import { renderRoutes, renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { ButtonLink } from './Button';
import { Page, PageShell } from './PageShell';
import { createMockHelpAdapter } from './help/helpIndex';

const helpAdapter = createMockHelpAdapter({
  version: 1,
  articles: {
    'about-page': {
      title: 'About this page',
      resource: 'PW_Help_about_page',
      page: 'article.html',
      steps: [{ number: 1, title: 'Look', instruction: 'Read it.' }],
    },
  },
  screens: { '#/other': [{ slug: 'about-page', step: 1 }] },
});

const routes = [
  {
    path: '/',
    element: (
      <PageShell
        appName="Portwood Console"
        productName="Portwood Workforce"
        nav={[
          { to: '/', label: 'Home', icon: 'home', end: true },
          { to: '/other', label: 'Other', icon: 'list' },
        ]}
        screenKeys={pathname => [`#${pathname}`]}
      >
        <Outlet />
      </PageShell>
    ),
    children: [
      {
        index: true,
        element: (
          <Page
            title="Home"
            intro="What needs you"
            actions={
              <ButtonLink to="/other" variant="go" icon="next" label="Go on" />
            }
          >
            <p>Body</p>
          </Page>
        ),
      },
      { path: 'other', element: <Page title="Other page" width="measure" /> },
    ],
  },
];

describe('PageShell', () => {
  it('has landmarks, a skip link, the brand, and navigation', async () => {
    renderRoutes(routes);
    expect(screen.getByRole('banner')).toHaveTextContent('Portwood Workforce');
    expect(screen.getByRole('main')).toHaveTextContent('Body');
    expect(
      screen.getByRole('navigation', { name: 'Main menu' })
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Home' })).toHaveClass(
      'pw-nav-link--active'
    );
    await expectNoAxeViolations();
  });

  it('skips to the page heading', async () => {
    const user = userEvent.setup();
    renderRoutes(routes);
    await user.click(
      screen.getByRole('link', { name: 'Skip to main content' })
    );
    expect(
      screen.getByRole('heading', { level: 1, name: 'Home' })
    ).toHaveFocus();
  });

  it('moves focus to the new page heading on navigation', async () => {
    const user = userEvent.setup();
    renderRoutes(routes);
    await user.click(screen.getByRole('link', { name: 'Go on' }));
    await waitFor(() =>
      expect(
        screen.getByRole('heading', { level: 1, name: 'Other page' })
      ).toHaveFocus()
    );
  });

  it('opens help for the screen on view and closes it again', async () => {
    const user = userEvent.setup();
    renderRoutes(routes, { route: '/other', helpAdapter });
    const button = screen.getByRole('button', { name: 'Help' });
    await user.click(button);
    expect(button).toHaveAttribute('aria-expanded', 'true');
    expect(
      await screen.findByRole('heading', { level: 3, name: 'About this page' })
    ).toBeInTheDocument();
    await user.click(button);
    expect(screen.queryByRole('complementary')).not.toBeInTheDocument();
  });
});

describe('Page', () => {
  it('shows an optional eyebrow and icon tile around the one h1', async () => {
    const { container } = renderWithProviders(
      <Page title="Today" eyebrow="Hours" icon="clock" intro="Check in." />
    );
    const heading = screen.getByRole('heading', { level: 1, name: 'Today' });
    expect(screen.getByText('Hours')).toBeInTheDocument();
    expect(heading.previousElementSibling).toHaveTextContent('Hours');
    expect(container.querySelector('.pw-page__icon svg')).not.toBeNull();
    await expectNoAxeViolations(container);
  });

  it('leaves the eyebrow and icon out when not given', () => {
    const { container } = renderWithProviders(<Page title="Programs" />);
    expect(container.querySelector('.pw-page__eyebrow')).toBeNull();
    expect(container.querySelector('.pw-page__icon')).toBeNull();
  });
});
