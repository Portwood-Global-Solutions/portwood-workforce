import { useEffect, useMemo, useState } from 'react';
import type {
  ConsoleClient,
  TeamDayStatus,
  TeamDayView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { readSfdcEnv } from '@/host/sfdcEnv';
import {
  Button,
  ButtonLink,
  HowItWorks,
  Icon,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  eventLink,
  isOpen,
  makeShiftLink,
  PARTNER_REPORT_ROUTE,
  TEAM_DAYS_HELP,
  TEAM_DAYS_PAGE_SIZE,
} from './teamDays';
import './teamDays.css';

/** Which requests the list shows. */
export type TeamDaysFilter = 'open' | 'all';

const OPEN_STATUSES: TeamDayStatus[] = ['New', 'In Review'];
const ALL_STATUSES: TeamDayStatus[] = [
  'New',
  'In Review',
  'Scheduled',
  'Declined',
  'Completed',
];

const STATUS_WORDS: Record<TeamDayStatus, MessageKey> = {
  New: 'teamDays.status.new',
  'In Review': 'teamDays.status.inReview',
  Scheduled: 'teamDays.status.scheduled',
  Declined: 'teamDays.status.declined',
  Completed: 'teamDays.status.completed',
};

const STATUS_TONES: Record<TeamDayStatus, StatusTone> = {
  New: 'info',
  'In Review': 'warning',
  Scheduled: 'success',
  Declined: 'danger',
  Completed: 'success',
};

/** Requests by their first date; requests with no dates go last. */
export function sortByDates(
  rows: TeamDayView[],
  soonestFirst: boolean
): TeamDayView[] {
  const first = (r: TeamDayView) => r.earliestDate ?? '';
  return [...rows].sort((a, b) => {
    if (!first(a) || !first(b)) {
      return Number(!first(a)) - Number(!first(b));
    }
    const order = first(a).localeCompare(first(b));
    const byDate = soonestFirst ? order : -order;
    return byDate || a.companyName.localeCompare(b.companyName);
  });
}

/** Team days (#/groups/team-days): company requests, a page at a time. */
export function TeamDaysScreen({ client }: { client: ConsoleClient }) {
  const { t, formatDate, formatNumber } = useI18n();
  const [filter, setFilter] = useState<TeamDaysFilter>('open');
  const [soonestFirst, setSoonestFirst] = useState(true);
  const [rows, setRows] = useState<TeamDayView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  usePageHelp(TEAM_DAYS_HELP);

  useEffect(() => {
    let active = true;
    client.groups
      .listTeamDayRequests({
        statuses: filter === 'open' ? OPEN_STATUSES : ALL_STATUSES,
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
  }, [client, filter, attempt]);

  const reload = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };
  const show = (next: TeamDaysFilter) => {
    setState('loading');
    setFilter(next);
  };

  const sorted = useMemo(
    () => sortByDates(rows, soonestFirst),
    [rows, soonestFirst]
  );
  const pages = Math.max(1, Math.ceil(sorted.length / TEAM_DAYS_PAGE_SIZE));
  const shown = sorted.slice(
    page * TEAM_DAYS_PAGE_SIZE,
    (page + 1) * TEAM_DAYS_PAGE_SIZE
  );
  const orgUrl = readSfdcEnv().orgUrl;

  const dates = (r: TeamDayView) => {
    if (!r.earliestDate) return t('teamDays.list.noDates');
    const start = formatDate(r.earliestDate);
    const end = formatDate(r.latestDate ?? r.earliestDate);
    return start === end ? start : t('teamDays.list.dateRange', { start, end });
  };
  const closedFlags = (r: TeamDayView) =>
    r.closedDays.map(c => (
      <span key={c.closedOn} className="pw-team-days__closed">
        <Icon name="warning" size="sm" />
        {c.reason
          ? t('teamDays.list.closed', {
              date: formatDate(c.closedOn),
              reason: c.reason,
            })
          : t('teamDays.list.closedNoReason', {
              date: formatDate(c.closedOn),
            })}
      </span>
    ));
  const next = (r: TeamDayView) => {
    if (r.eventId) {
      return (
        <a
          className="pw-button pw-button--plain"
          href={eventLink(r.eventId, orgUrl)}
          target="_blank"
          rel="noopener noreferrer"
          data-pw-action="plain"
          aria-label={t('teamDays.list.openEventFor', {
            company: r.companyName,
          })}
        >
          <Icon name="link" />
          {t('teamDays.list.openEvent')}
        </a>
      );
    }
    if (!isOpen(r)) return null;
    return (
      <ButtonLink
        to={makeShiftLink(r.requestId)}
        icon="add"
        label={t('teamDays.list.makeShift')}
        aria-label={t('teamDays.list.makeShiftFor', {
          company: r.companyName,
        })}
      />
    );
  };

  const columns: TableColumn<TeamDayView>[] = [
    {
      id: 'company',
      header: t('teamDays.list.company'),
      cell: r => r.companyName,
      rowHeader: true,
    },
    {
      id: 'people',
      header: t('teamDays.list.people'),
      cell: r => formatNumber(r.headcount),
      align: 'end',
    },
    {
      id: 'dates',
      header: t('teamDays.list.dates'),
      cell: r => (
        <div className="pw-team-days__dates">
          <span>{dates(r)}</span>
          {closedFlags(r)}
        </div>
      ),
    },
    {
      id: 'status',
      header: t('teamDays.list.status'),
      cell: r => (
        <StatusBadge
          tone={STATUS_TONES[r.status]}
          label={t(STATUS_WORDS[r.status])}
        />
      ),
    },
    {
      id: 'next',
      header: t('teamDays.list.action'),
      cell: next,
      align: 'end',
    },
  ];

  const emptyAction =
    filter === 'open' ? (
      <Button
        icon="list"
        label={t('teamDays.list.empty.all')}
        onClick={() => show('all')}
      />
    ) : (
      <Button
        icon="retry"
        label={t('teamDays.list.empty.retry')}
        onClick={reload}
      />
    );

  return (
    <Page
      title={t('teamDays.menu')}
      eyebrow={t('console.menu.section.events')}
      icon="people"
      intro={t('teamDays.intro')}
      actions={
        <ButtonLink
          to={PARTNER_REPORT_ROUTE}
          icon="chart"
          label={t('teamDays.list.report')}
        />
      }
    >
      <HowItWorks
        title={t('teamDays.how.title')}
        steps={[
          t('teamDays.how.pick'),
          t('teamDays.how.make'),
          t('teamDays.how.report'),
        ]}
      />
      <div className="pw-team-days__toolbar">
        <SelectField
          name="show"
          label={t('teamDays.list.show')}
          required
          value={filter}
          onChange={value => show(value === 'all' ? 'all' : 'open')}
          options={[
            { value: 'open', label: t('teamDays.list.show.open') },
            { value: 'all', label: t('teamDays.list.show.all') },
          ]}
        />
        <Button
          icon={soonestFirst ? 'up' : 'down'}
          label={t(
            soonestFirst
              ? 'teamDays.list.sort.soonest'
              : 'teamDays.list.sort.latest'
          )}
          onClick={() => {
            setSoonestFirst(s => !s);
            setPage(0);
          }}
        />
      </div>
      <Table
        caption={t('teamDays.list.caption', {
          count: formatNumber(sorted.length),
        })}
        columns={columns}
        rows={shown}
        rowKey={r => r.requestId}
        state={state}
        emptyMessage={t('teamDays.list.empty')}
        emptyAction={emptyAction}
        onRetry={reload}
      />
      {pages > 1 && (
        <nav
          className="pw-team-days__pager"
          aria-label={t('teamDays.list.pager')}
        >
          <Button
            icon="back"
            label={t('teamDays.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('teamDays.list.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('teamDays.list.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
