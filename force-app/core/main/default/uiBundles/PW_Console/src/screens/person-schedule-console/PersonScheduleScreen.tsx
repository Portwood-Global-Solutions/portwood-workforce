import { useEffect, useMemo, useState } from 'react';
import type {
  AssignmentView,
  ConsoleClient,
  HoursTotals,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  Page,
  StatTile,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import {
  clock,
  errorKey,
  rangeFor,
  SCHEDULE_PAGE_SIZE,
  sortSchedule,
  STATUS_TONES,
  STATUS_WORDS,
  type ScheduleView,
} from './schedule';
import './person-schedule.css';

type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; request: string; messageKey: MessageKey }
  | { kind: 'ready'; request: string; rows: AssignmentView[] };

export interface PersonScheduleScreenProps {
  client: ConsoleClient;
  /** The person, from the address (#/people/<contactId>/schedule). */
  contactId: string;
  /** Today, for the Upcoming and Past ranges. Tests pass a fixed day. */
  today?: () => Date;
}

/** One person's shifts (listPersonSchedule), Upcoming and Past, with totals (getHoursTotals). */
export function PersonScheduleScreen({
  client,
  contactId,
  today = () => new Date(),
}: PersonScheduleScreenProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const [view, setView] = useState<ScheduleView>('upcoming');
  const [page, setPage] = useState(0);
  const [answer, setAnswer] = useState<Loaded>({ kind: 'loading' });
  const [totals, setTotals] = useState<HoursTotals | null>(null);
  const [day] = useState(today);
  const [version, setVersion] = useState(0);

  const request = `${contactId}#${view}#${version}`;
  useEffect(() => {
    let active = true;
    client.assignment
      .listPersonSchedule({ contactId, range: rangeFor(view, day) })
      .then(rows => {
        if (active) {
          setAnswer({ kind: 'ready', request, rows: sortSchedule(rows, view) });
        }
      })
      .catch((error: unknown) => {
        if (active) {
          setAnswer({ kind: 'failed', request, messageKey: errorKey(error) });
        }
      });
    return () => {
      active = false;
    };
  }, [client, contactId, view, day, request]);

  useEffect(() => {
    let active = true;
    client.hours
      .getHoursTotals({ contactIds: [contactId] })
      .then(found => {
        if (active)
          setTotals(found.find(row => row.contactId === contactId) ?? null);
      })
      .catch(() => {
        if (active) setTotals(null);
      });
    return () => {
      active = false;
    };
  }, [client, contactId]);

  const loaded: Loaded =
    answer.kind !== 'loading' && answer.request === request
      ? answer
      : { kind: 'loading' };
  const rows = loaded.kind === 'ready' ? loaded.rows : [];
  const pages = Math.max(1, Math.ceil(rows.length / SCHEDULE_PAGE_SIZE));
  const shown = rows.slice(
    page * SCHEDULE_PAGE_SIZE,
    (page + 1) * SCHEDULE_PAGE_SIZE
  );
  const name = rows[0]?.contactName;

  const columns = useMemo<TableColumn<AssignmentView>[]>(
    () => [
      {
        id: 'shift',
        header: t('personSchedule.column.shift'),
        rowHeader: true,
        cell: row =>
          t('personSchedule.row.shift', {
            role: row.roleName,
            shift: row.shiftName,
          }),
      },
      {
        id: 'when',
        header: t('personSchedule.column.when'),
        cell: row =>
          t('personSchedule.row.when', {
            day: i18n.formatDate(new Date(row.startsAt), 'full'),
            time: i18n.formatTimeRange(clock(row.startsAt), clock(row.endsAt)),
          }),
      },
      {
        id: 'where',
        header: t('personSchedule.column.where'),
        cell: row => row.locationName ?? '',
      },
      {
        id: 'status',
        header: t('personSchedule.column.status'),
        cell: row => (
          <StatusBadge
            tone={STATUS_TONES[row.status]}
            label={t(STATUS_WORDS[row.status])}
          />
        ),
      },
      {
        id: 'hours',
        header: t('personSchedule.column.hours'),
        align: 'end',
        cell: row =>
          row.hours == null
            ? t('personSchedule.row.noHours')
            : i18n.formatNumber(row.hours),
      },
    ],
    [i18n, t]
  );

  const pick = (next: ScheduleView) => {
    setView(next);
    setPage(0);
  };

  return (
    <Page
      title={
        name
          ? t('personSchedule.titleFor', { person: name })
          : t('personSchedule.title')
      }
      intro={t('personSchedule.intro')}
    >
      {totals && (
        <section
          className="pw-schedule__totals"
          aria-label={t('personSchedule.totals.label')}
        >
          <StatTile
            icon="clock"
            label={t('personSchedule.totals.thisYear')}
            value={i18n.formatNumber(totals.hoursThisYear)}
          />
          <StatTile
            icon="clock"
            label={t('personSchedule.totals.lifetime')}
            value={i18n.formatNumber(totals.lifetimeHours)}
          />
          <StatTile
            icon="check"
            label={t('personSchedule.totals.completed')}
            value={i18n.formatNumber(totals.shiftsCompleted)}
          />
          <StatTile
            icon="warning"
            label={t('personSchedule.totals.noShows')}
            value={i18n.formatNumber(totals.noShows)}
          />
          <p className="pw-muted pw-schedule__note">
            {t('personSchedule.totals.note')}
          </p>
        </section>
      )}
      <div
        className="pw-schedule__bar"
        role="group"
        aria-label={t('personSchedule.view.label')}
      >
        <Button
          icon="calendar"
          label={t('personSchedule.view.upcoming')}
          variant={view === 'upcoming' ? 'go' : 'plain'}
          aria-pressed={view === 'upcoming'}
          onClick={() => pick('upcoming')}
        />
        <Button
          icon="list"
          label={t('personSchedule.view.past')}
          variant={view === 'past' ? 'go' : 'plain'}
          aria-pressed={view === 'past'}
          onClick={() => pick('past')}
        />
      </div>
      <Table
        caption={t(`personSchedule.caption.${view}`)}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        state={
          loaded.kind === 'loading'
            ? 'loading'
            : loaded.kind === 'failed'
              ? 'error'
              : 'ready'
        }
        errorMessage={
          loaded.kind === 'failed' ? t(loaded.messageKey) : undefined
        }
        onRetry={() => setVersion(v => v + 1)}
        emptyMessage={t(`personSchedule.empty.${view}`)}
      />
      {pages > 1 && (
        <nav
          className="pw-schedule__bar"
          aria-label={t('personSchedule.page', { page: page + 1, pages })}
        >
          <Button
            icon="back"
            label={t('personSchedule.page.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('personSchedule.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('personSchedule.page.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
