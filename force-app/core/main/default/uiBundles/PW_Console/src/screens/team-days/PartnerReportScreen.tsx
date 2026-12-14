import { useEffect, useMemo, useState } from 'react';
import type { ConsoleClient, PartnerReportRow } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  DateField,
  Page,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  TEAM_DAYS_HELP,
  TEAM_DAYS_PAGE_SIZE,
  TEAM_DAYS_ROUTE,
} from './teamDays';
import './teamDays.css';

function isoDay(at: Date): string {
  const month = String(at.getMonth() + 1).padStart(2, '0');
  const day = String(at.getDate()).padStart(2, '0');
  return `${at.getFullYear()}-${month}-${day}`;
}

/** The first and last day of the month that holds the given day. */
export function monthOf(today: Date = new Date()): {
  startDate: string;
  endDate: string;
} {
  const first = new Date(today.getFullYear(), today.getMonth(), 1);
  const last = new Date(today.getFullYear(), today.getMonth() + 1, 0);
  return { startDate: isoDay(first), endDate: isoDay(last) };
}

/** Companies by the amount they match, largest first, then by name. */
export function byAmount(rows: PartnerReportRow[]): PartnerReportRow[] {
  return [...rows].sort(
    (a, b) =>
      b.matchingAmount - a.matchingAmount ||
      a.companyName.localeCompare(b.companyName)
  );
}

/** Partner report (#/groups/partner-report): hours and matches by company. */
export function PartnerReportScreen({ client }: { client: ConsoleClient }) {
  const { t, locale, formatNumber } = useI18n();
  const [range, setRange] = useState(() => monthOf());
  const [rows, setRows] = useState<PartnerReportRow[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  usePageHelp(TEAM_DAYS_HELP);

  const badRange =
    !range.startDate || !range.endDate || range.endDate < range.startDate;

  useEffect(() => {
    if (badRange) return;
    let active = true;
    client.groups.getPartnerReport({ range }).then(
      found => {
        if (!active) return;
        setRows(byAmount(found));
        setPage(0);
        setState('ready');
      },
      () => active && setState('error')
    );
    return () => {
      active = false;
    };
  }, [badRange, client, range, attempt]);

  const money = useMemo(
    () =>
      new Intl.NumberFormat(locale, {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      }),
    [locale]
  );
  const change = (next: Partial<typeof range>) => {
    setState('loading');
    setRange(r => ({ ...r, ...next }));
  };
  const retry = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const pages = Math.max(1, Math.ceil(rows.length / TEAM_DAYS_PAGE_SIZE));
  const shown = rows.slice(
    page * TEAM_DAYS_PAGE_SIZE,
    (page + 1) * TEAM_DAYS_PAGE_SIZE
  );
  const columns: TableColumn<PartnerReportRow>[] = [
    {
      id: 'company',
      header: t('teamDays.report.company'),
      cell: r => r.companyName,
      rowHeader: true,
    },
    {
      id: 'volunteers',
      header: t('teamDays.report.volunteers'),
      cell: r => formatNumber(r.volunteers),
      align: 'end',
    },
    {
      id: 'hours',
      header: t('teamDays.report.hours'),
      cell: r => formatNumber(r.hours),
      align: 'end',
    },
    {
      id: 'rate',
      header: t('teamDays.report.rate'),
      cell: r => money.format(r.matchingRate),
      align: 'end',
    },
    {
      id: 'amount',
      header: t('teamDays.report.amount'),
      cell: r => money.format(r.matchingAmount),
      align: 'end',
    },
  ];

  return (
    <Page
      title={t('teamDays.report.title')}
      eyebrow={t('console.menu.section.reports')}
      icon="chart"
      intro={t('teamDays.report.intro')}
      actions={
        <ButtonLink
          to={TEAM_DAYS_ROUTE}
          icon="back"
          label={t('teamDays.report.back')}
        />
      }
    >
      <div className="pw-team-days__toolbar">
        <DateField
          name="startDate"
          label={t('teamDays.report.from')}
          required
          value={range.startDate}
          onChange={startDate => change({ startDate })}
        />
        <DateField
          name="endDate"
          label={t('teamDays.report.to')}
          required
          value={range.endDate}
          onChange={endDate => change({ endDate })}
          {...(badRange ? { error: t('teamDays.report.badRange') } : {})}
        />
      </div>
      {!badRange && (
        <Table
          caption={t('teamDays.report.caption', {
            count: formatNumber(rows.length),
          })}
          columns={columns}
          rows={shown}
          rowKey={r => r.accountId}
          state={state}
          emptyMessage={t('teamDays.report.empty')}
          emptyAction={
            <Button
              icon="calendar"
              label={t('teamDays.report.thisMonth')}
              onClick={() => change(monthOf())}
            />
          }
          onRetry={retry}
        />
      )}
      {!badRange && pages > 1 && (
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
