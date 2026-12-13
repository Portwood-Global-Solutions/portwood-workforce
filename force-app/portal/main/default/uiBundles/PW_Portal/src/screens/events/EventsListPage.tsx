import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import type { PortalClient, PublicEventView } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Page, Table, type TableColumn, type TableState } from '@/ui';
import { clock, eventPath, EVENTS_PAGE_SIZE, sortEvents } from './portalEvents';
import './events.css';

/** Events (#/events): upcoming public events, a page at a time. Calls only public operations. */
export function EventsListPage({ client }: { client: PortalClient }) {
  const { t, formatDate, formatNumber, formatTimeRange } = useI18n();
  const [events, setEvents] = useState<PublicEventView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [latestFirst, setLatestFirst] = useState(false);
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let active = true;
    client.eventRegistration
      .listPublicEvents({
        query: {
          range: null,
          programIds: [],
          chapterIds: [],
          searchText: null,
        },
      })
      .then(
        found => {
          if (!active) return;
          setEvents(found);
          setState('ready');
        },
        () => active && setState('error')
      );
    return () => {
      active = false;
    };
  }, [client, attempt]);

  const sorted = sortEvents(events, latestFirst);
  const pages = Math.max(1, Math.ceil(sorted.length / EVENTS_PAGE_SIZE));
  const shown = sorted.slice(
    page * EVENTS_PAGE_SIZE,
    (page + 1) * EVENTS_PAGE_SIZE
  );
  const spots = (e: PublicEventView) => {
    if (e.spotsLeft === null || e.spotsLeft === undefined) {
      return t('portalEvents.list.open');
    }
    return e.spotsLeft === 0
      ? t('portalEvents.list.full')
      : formatNumber(e.spotsLeft);
  };
  const columns: TableColumn<PublicEventView>[] = [
    {
      id: 'name',
      header: t('portalEvents.list.name'),
      cell: e => <Link to={eventPath(e.eventId)}>{e.name}</Link>,
      rowHeader: true,
    },
    {
      id: 'when',
      header: t('portalEvents.list.when'),
      cell: e => (
        <span className="pw-portal-events__when">
          <span>{formatDate(new Date(e.startsAt))}</span>
          <span>{formatTimeRange(clock(e.startsAt), clock(e.endsAt))}</span>
        </span>
      ),
    },
    {
      id: 'where',
      header: t('portalEvents.list.where'),
      cell: e =>
        e.locationName ?? (e.virtualEvent ? t('portalEvents.list.online') : ''),
    },
    {
      id: 'spots',
      header: t('portalEvents.list.spots'),
      cell: spots,
      align: 'end',
    },
  ];

  return (
    <Page
      title={t('portalEvents.list.title')}
      intro={t('portalEvents.list.intro')}
      actions={
        <Button
          icon="repeat"
          label={t(
            latestFirst
              ? 'portalEvents.list.soonest'
              : 'portalEvents.list.latest'
          )}
          onClick={() => {
            setLatestFirst(!latestFirst);
            setPage(0);
          }}
        />
      }
    >
      <div className="pw-portal-events__scroll">
        <Table
          caption={t('portalEvents.list.caption')}
          columns={columns}
          rows={shown}
          rowKey={e => e.eventId}
          state={state}
          emptyMessage={t('portalEvents.list.empty')}
          onRetry={() => {
            setState('loading');
            setAttempt(n => n + 1);
          }}
        />
      </div>
      {pages > 1 && (
        <nav
          className="pw-portal-events__pager"
          aria-label={t('portalEvents.list.pages')}
        >
          <Button
            icon="back"
            label={t('portalEvents.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('portalEvents.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('portalEvents.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
