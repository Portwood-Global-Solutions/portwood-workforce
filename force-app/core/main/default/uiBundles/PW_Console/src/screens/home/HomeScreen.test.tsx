import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes } from 'react-router';
import { describe, expect, it } from 'vitest';
import { ApiProvider } from '@/api/ApiProvider';
import type { HomeTodo } from '@/api/generated';
import {
  createMockTransport,
  sample,
  type MockTransportOptions,
} from '@/api/mocks';
import type { Locale } from '@/i18n';
import { expectNoAxeViolations } from '@/test/axe';
import { renderWithProviders } from '@/test/render';
import { HomeScreen } from './HomeScreen';
import { byPriority, PAGE_SIZE, todoPath } from './HomeTodos';
import { route } from './route';

/** The lines the INS-001 scenario expects for Casey Coordinator, in priority order. */
const caseyTodos: HomeTodo[] = [
  sample('HomeTodo', {
    kind: 'ShiftsShort',
    count: 1,
    labelKey: 'insights.todo.shiftsShort',
    route: '#/shifts',
    priority: 4,
  }),
  sample('HomeTodo', {
    kind: 'ApplicationsToReview',
    count: 3,
    labelKey: 'insights.todo.applicationsToReview',
    route: '#/applications',
    priority: 1,
  }),
  sample('HomeTodo', {
    kind: 'HoursToApprove',
    count: 4,
    labelKey: 'insights.todo.hoursToApprove',
    route: '#/hours/approve',
    priority: 2,
  }),
];

function manyTodos(count: number): HomeTodo[] {
  return Array.from({ length: count }, (_, index) =>
    sample('HomeTodo', {
      kind: `Kind${String(index).padStart(3, '0')}` as HomeTodo['kind'],
      count: index + 1,
      labelKey: 'insights.todo.hoursToApprove',
      route: '#/hours/approve',
      priority: index + 1,
    })
  );
}

function setup(
  todos: HomeTodo[] | null,
  options: MockTransportOptions = {},
  locale: Locale = 'en'
) {
  const transport = createMockTransport({
    ...options,
    handlers: todos
      ? { 'Insights.getHomeTodos': () => structuredClone(todos) }
      : {},
  });
  const user = userEvent.setup();
  renderWithProviders(
    <ApiProvider transport={transport}>
      <Routes>
        <Route path="/" element={<HomeScreen />} />
        <Route path="/hours/approve" element={<p>Approve hours screen</p>} />
      </Routes>
    </ApiProvider>,
    { locale }
  );
  return { transport, user };
}

const rows = () => screen.getAllByRole('row').slice(1);

describe('Console Home to-do list (INS-004)', () => {
  it('renders the fixture answer on the mock transport', async () => {
    const { transport } = setup(null);
    // The fixture line has a label key the catalog does not know, so the kind shows.
    expect(
      await screen.findByRole('link', { name: 'ApplicationsToReview' })
    ).toHaveAttribute('href', '/sample');
    expect(transport.calls.map(call => call.key)).toEqual([
      'Insights.getHomeTodos',
    ]);
  });

  it('shows each line with its count, highest priority first', async () => {
    setup(caseyTodos);
    expect(
      await screen.findByRole('link', { name: 'Applications to review' })
    ).toBeInTheDocument();
    const shown = rows().map(row => within(row).getByRole('link').textContent);
    expect(shown).toEqual([
      'Applications to review',
      'Hours to approve',
      'Shifts that need people',
    ]);
    expect(within(rows()[1]!).getByText('4')).toBeInTheDocument();
    expect(
      screen.getByRole('link', { name: 'Shifts that need people' })
    ).toHaveAttribute('href', '/shifts');
  });

  it('opens the screen a to-do names', async () => {
    const { user } = setup(caseyTodos);
    await user.click(
      await screen.findByRole('link', { name: 'Hours to approve' })
    );
    expect(await screen.findByText('Approve hours screen')).toBeInTheDocument();
  });

  it('says you are all caught up when nothing waits', async () => {
    setup([]);
    expect(
      await screen.findByText('You are all caught up.')
    ).toBeInTheDocument();
  });

  it('shows the plain message and tries again after a failure', async () => {
    const { transport, user } = setup(caseyTodos, {
      failures: { 'Insights.getHomeTodos': 'PW_Error_Not_Authorized' },
    });
    expect(
      await screen.findByText('ask a coordinator for access', { exact: false })
    ).toBeInTheDocument();
    expect(document.body.textContent).not.toContain('PW_Error');
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    await waitFor(() =>
      expect(
        transport.calls.filter(call => call.key === 'Insights.getHomeTodos')
      ).toHaveLength(2)
    );
  });

  it('pages 200 lines and stays usable by keyboard', async () => {
    const { user } = setup(manyTodos(200));
    await screen.findByText('Page 1 of 8');
    expect(rows()).toHaveLength(PAGE_SIZE);
    expect(within(rows()[0]!).getByText('1')).toBeInTheDocument();
    const next = screen.getByRole('button', { name: 'More' });
    next.focus();
    await user.keyboard('{Enter}');
    expect(screen.getByText('Page 2 of 8')).toBeInTheDocument();
    expect(within(rows()[0]!).getByText('26')).toBeInTheDocument();
    await user.tab({ shift: true });
    expect(document.activeElement).not.toBe(document.body);
    expect(screen.getByRole('button', { name: 'Back' })).toBeEnabled();
  });

  it('every control is reachable by keyboard and axe finds nothing', async () => {
    const { user } = setup(caseyTodos);
    await screen.findByRole('link', { name: 'Applications to review' });
    const links = screen.getAllByRole('link', { name: /review|approve|need/ });
    for (const link of links) {
      await user.tab();
      expect(document.activeElement).toBeTruthy();
      expect(link).toBeVisible();
    }
    await expectNoAxeViolations();
  });

  it('uses the catalog for every word, in Spanish too', async () => {
    setup(caseyTodos, {}, 'es');
    expect(
      await screen.findByRole('link', { name: 'Horas por aprobar' })
    ).toBeInTheDocument();
    expect(screen.getByText('Lo que te necesita hoy')).toBeInTheDocument();
  });

  it('keeps priority order and turns routes into Console paths', () => {
    expect(byPriority(caseyTodos).map(todo => todo.priority)).toEqual([
      1, 2, 4,
    ]);
    expect(todoPath('#/hours/approve')).toBe('/hours/approve');
    expect(todoPath('hours/approve')).toBe('/hours/approve');
    expect(route.path).toBe('home');
    expect(route.menu).toBeUndefined();
  });
});
