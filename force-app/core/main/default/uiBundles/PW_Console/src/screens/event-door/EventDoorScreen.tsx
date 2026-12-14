import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router';
import type { ConsoleClient, EventView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  LinkButton,
  Notice,
  Page,
  Table,
  type TableColumn,
  type TableState,
} from '@/ui';
import { DoorPanel } from './DoorPanel';
import {
  clock,
  DOOR_PAGE_SIZE,
  isoDay,
  noTickets,
  sortEvents,
  type TicketLoader,
} from './eventDoor';
import './eventDoor.css';

export interface EventDoorScreenProps {
  client: ConsoleClient;
  today?: Date;
  loadTickets?: TicketLoader;
}

/** Door (#/events/door): pick today's event, scan tickets, add walk-ups. */
export function EventDoorScreen({
  client,
  today = new Date(),
  loadTickets = noTickets,
}: EventDoorScreenProps) {
  const { t, formatTimeRange } = useI18n();
  const [params, setParams] = useSearchParams();
  const [events, setEvents] = useState<EventView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [latestFirst, setLatestFirst] = useState(false);
  const [attempt, setAttempt] = useState(0);
  const day = isoDay(today);
  const chosenId = params.get('event');

  useEffect(() => {
    let active = true;
    client.eventRegistration
      .listEvents({
        query: {
          range: { startDate: day, endDate: day },
          programIds: [],
          statuses: ['Published'],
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
  }, [client, day, attempt]);

  const chosen = events.find(e => e.eventId === chosenId);
  if (chosen) {
    return (
      <Page title={t('eventDoor.title')} intro={t('eventDoor.intro')}>
        <LinkButton
          label={t('eventDoor.change')}
          icon="back"
          onClick={() => setParams({})}
        />
        <DoorPanel
          key={chosen.eventId}
          client={client}
          event={chosen}
          loadTickets={loadTickets}
        />
      </Page>
    );
  }

  const sorted = sortEvents(events, latestFirst);
  const pages = Math.max(1, Math.ceil(sorted.length / DOOR_PAGE_SIZE));
  const shown = sorted.slice(
    page * DOOR_PAGE_SIZE,
    (page + 1) * DOOR_PAGE_SIZE
  );
  const columns: TableColumn<EventView>[] = [
    {
      id: 'name',
      header: t('eventDoor.events.name'),
      cell: e => e.name,
      rowHeader: true,
    },
    {
      id: 'when',
      header: t('eventDoor.events.when'),
      cell: e => formatTimeRange(clock(e.startsAt), clock(e.endsAt)),
    },
    {
      id: 'open',
      header: t('eventDoor.events.open'),
      cell: e => (
        <Button
          icon="next"
          label={t('eventDoor.events.open')}
          aria-label={t('eventDoor.events.openNamed', { name: e.name })}
          onClick={() => setParams({ event: e.eventId })}
        />
      ),
    },
  ];

  return (
    <Page
      title={t('eventDoor.title')}
      intro={t('eventDoor.intro')}
      actions={
        <Button
          icon="repeat"
          label={t(
            latestFirst ? 'eventDoor.events.soonest' : 'eventDoor.events.latest'
          )}
          onClick={() => {
            setLatestFirst(!latestFirst);
            setPage(0);
          }}
        />
      }
    >
      {chosenId && state === 'ready' && (
        <Notice tone="warning" role="status">
          {t('eventDoor.notFound')}
        </Notice>
      )}
      <Table
        caption={t('eventDoor.events.caption')}
        columns={columns}
        rows={shown}
        rowKey={e => e.eventId}
        state={state}
        emptyMessage={t('eventDoor.events.empty')}
        onRetry={() => {
          setState('loading');
          setAttempt(n => n + 1);
        }}
      />
      {pages > 1 && (
        <nav className="pw-door-pager" aria-label={t('eventDoor.events.pages')}>
          <Button
            icon="back"
            label={t('eventDoor.events.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('eventDoor.events.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('eventDoor.events.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
