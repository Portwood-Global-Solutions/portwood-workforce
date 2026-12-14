import { useCallback, useEffect, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { HomeTodo } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Card,
  Table,
  type TableColumn,
  type TableState,
} from '@/ui';
import './home.css';

/** Lines per page; Home rarely has more than a handful. */
export const PAGE_SIZE = 25;

type Loaded =
  | { status: 'loading' }
  | { status: 'loaded'; todos: HomeTodo[] }
  | { status: 'failed'; message: string };

/** The Console route of a to-do: its route without the leading hash. */
export function todoPath(route: string): string {
  const path = route.startsWith('#') ? route.slice(1) : route;
  return path.startsWith('/') ? path : `/${path}`;
}

/** The lines highest priority first; the service already sends them so, this keeps it steady. */
export function byPriority(todos: HomeTodo[]): HomeTodo[] {
  return [...todos].sort(
    (a, b) => a.priority - b.priority || a.kind.localeCompare(b.kind)
  );
}

/** What needs doing today, from Insights.getHomeTodos, each a link to the screen that does it. */
export function HomeTodos() {
  const { t, has } = useI18n();
  const client = useConsoleClient();
  const [loaded, setLoaded] = useState<Loaded>({ status: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(1);
  const retry = useCallback(() => {
    setLoaded({ status: 'loading' });
    setAttempt(n => n + 1);
  }, []);

  useEffect(() => {
    let active = true;
    client.insights
      .getHomeTodos()
      .then(todos => {
        if (!active) return;
        setLoaded({ status: 'loaded', todos: byPriority(todos) });
        setPage(1);
      })
      .catch(
        (error: unknown) =>
          active &&
          setLoaded({ status: 'failed', message: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, t, attempt]);

  const todos = loaded.status === 'loaded' ? loaded.todos : [];
  const pages = Math.max(1, Math.ceil(todos.length / PAGE_SIZE));
  const shown = todos.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
  let state: TableState = 'ready';
  if (loaded.status === 'loading') state = 'loading';
  else if (loaded.status === 'failed') state = 'error';

  const columns: TableColumn<HomeTodo>[] = [
    {
      id: 'task',
      header: t('home.todos.column.task'),
      rowHeader: true,
      cell: todo => (
        <ButtonLink
          to={todoPath(todo.route)}
          icon="next"
          iconPosition="end"
          label={has(todo.labelKey) ? t(todo.labelKey) : todo.kind}
        />
      ),
    },
    {
      id: 'count',
      header: t('home.todos.column.count'),
      align: 'end',
      cell: todo => todo.count,
    },
  ];

  return (
    <Card title={t('home.todos.title')} icon="list">
      <Table
        caption={t('home.todos.caption')}
        captionHidden
        columns={columns}
        rows={shown}
        rowKey={todo => todo.kind}
        state={state}
        emptyMessage={t('home.todos.empty')}
        errorMessage={loaded.status === 'failed' ? loaded.message : undefined}
        onRetry={retry}
      />
      {pages > 1 && (
        <div className="pw-home-todos__pages">
          <Button
            icon="back"
            label={t('home.todos.previous')}
            disabled={page === 1}
            onClick={() => setPage(p => Math.max(1, p - 1))}
          />
          <p role="status" className="pw-muted">
            {t('home.todos.page', { page, pages })}
          </p>
          <Button
            icon="next"
            iconPosition="end"
            label={t('home.todos.next')}
            disabled={page === pages}
            onClick={() => setPage(p => Math.min(pages, p + 1))}
          />
        </div>
      )}
    </Card>
  );
}
