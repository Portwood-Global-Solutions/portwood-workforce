import { useEffect, useState } from 'react';
import type { ConsoleClient, EventView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  StatusBadge,
  Table,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { NEW_EVENT_ROUTE } from './eventWizard';
import './events.css';

export const EVENTS_PAGE_SIZE = 25;
/** The list shows events that start from today through this many days ahead. */
export const EVENTS_DAYS_AHEAD = 90;

const STATUS: Record<
  EventView['status'],
  { key: MessageKey; tone: StatusTone }
> = {
  Draft: { key: 'events.status.draft', tone: 'info' },
  Published: { key: 'events.status.published', tone: 'success' },
  Cancelled: { key: 'events.status.cancelled', tone: 'warning' },
  Completed: { key: 'events.status.completed', tone: 'info' },
};

/** A day as YYYY-MM-DD in the browser's time zone. */
export function isoDay(day: Date): string {
  const month = String(day.getMonth() + 1).padStart(2, '0');
  const date = String(day.getDate()).padStart(2, '0');
  return `${day.getFullYear()}-${month}-${date}`;
}

/** The time of day of an ISO date-time, as HH:mm in the browser's time zone. */
function clock(iso: string): string {
  const at = new Date(iso);
  const hours = String(at.getHours()).padStart(2, '0');
  const minutes = String(at.getMinutes()).padStart(2, '0');
  return `${hours}:${minutes}`;
}

/** Events (#/events): what is coming up, soonest first, a page at a time. */
export function EventsScreen({
  client,
  today = new Date(),
}: {
  client: ConsoleClient;
  today?: Date;
}) {
  const { t, formatNumber, formatDate, formatTimeRange } = useI18n();
  const [rows, setRows] = useState<EventView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [latestFirst, setLatestFirst] = useState(false);
  const [attempt, setAttempt] = useState(0);
  const startDate = isoDay(today);

  useEffect(() => {
    let active = true;
    const end = new Date(`${startDate}T00:00:00`);
    end.setDate(end.getDate() + EVENTS_DAYS_AHEAD);
    client.eventRegistration
      .listEvents({
        query: {
          range: { startDate, endDate: isoDay(end) },
          programIds: [],
          statuses: [],
        },
      })
      .then(
        found => {
          if (!active) return;
          setRows(found);
          setPage(0);
          setState('ready');
        },
        () => active && setState('error')
      );
    return () => {
      active = false;
    };
  }, [client, attempt, startDate]);

  const retry = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const sorted = [...rows].sort((a, b) => {
    const order = a.startsAt.localeCompare(b.startsAt);
    return latestFirst ? -order : order;
  });
  const pages = Math.max(1, Math.ceil(sorted.length / EVENTS_PAGE_SIZE));
  const shown = sorted.slice(
    page * EVENTS_PAGE_SIZE,
    (page + 1) * EVENTS_PAGE_SIZE
  );
  const columns: TableColumn<EventView>[] = [
    {
      id: 'name',
      header: t('events.list.name'),
      cell: e => e.name,
      rowHeader: true,
    },
    {
      id: 'when',
      header: t('events.list.when'),
      cell: e => (
        <span className="pw-events-when">
          <span>{formatDate(new Date(e.startsAt))}</span>
          <span className="pw-muted">
            {formatTimeRange(clock(e.startsAt), clock(e.endsAt))}
          </span>
        </span>
      ),
    },
    {
      id: 'status',
      header: t('events.list.status'),
      cell: e => (
        <StatusBadge
          tone={STATUS[e.status].tone}
          label={t(STATUS[e.status].key)}
        />
      ),
    },
    {
      id: 'registered',
      header: t('events.list.registered'),
      cell: e => formatNumber(e.registered),
      align: 'end',
    },
  ];
  const actions = (
    <>
      <Button
        icon="repeat"
        label={t(latestFirst ? 'events.list.soonest' : 'events.list.latest')}
        onClick={() => {
          setLatestFirst(!latestFirst);
          setPage(0);
        }}
      />
      <ButtonLink
        variant="go"
        to={NEW_EVENT_ROUTE}
        icon="add"
        label={t('events.list.new')}
      />
    </>
  );

  return (
    <Page
      title={t('events.list.title')}
      intro={t('events.list.intro')}
      actions={actions}
    >
      <Table
        caption={t('events.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={e => e.eventId}
        state={state}
        emptyMessage={t('events.list.empty')}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav className="pw-events-pager" aria-label={t('events.list.pages')}>
          <Button
            icon="back"
            label={t('events.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('events.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('events.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
