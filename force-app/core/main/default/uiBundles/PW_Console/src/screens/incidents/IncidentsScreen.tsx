import { useEffect, useRef, useState, type FormEvent } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  IncidentSeverity,
  IncidentStatus,
  IncidentView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import { IncidentDetail } from './IncidentDetail';
import {
  bySeverity,
  INCIDENTS_HELP,
  kindKey,
  pageCount,
  pageOf,
  REPORT_ROUTE,
  SEVERITIES,
  severityKey,
  severityTone,
  STATUSES,
  statusKey,
  statusTone,
  withSaved,
} from './incidents';
import { isoTime } from './reportWizard';
import './incidents.css';

interface Filter {
  status: string;
  severity: string;
}

const ALL = '';

/**
 * Incidents (#/incidents): every incident the person may see, most serious first, 25 a page,
 * with a status and severity filter. Opening one shows it; the safety officer follows it up.
 */
export function IncidentsScreen({ client }: { client: ConsoleClient }) {
  const { t, formatDate, formatTime } = useI18n();
  const [rows, setRows] = useState<IncidentView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [listError, setListError] = useState<string | undefined>();
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Filter>({ status: ALL, severity: ALL });
  const [filter, setFilter] = useState<Filter>(picked);
  const [attempt, setAttempt] = useState(0);
  const [open, setOpen] = useState<IncidentView | null>(null);
  const detailHeading = useRef<HTMLHeadingElement>(null);
  const openId = open?.incidentId;
  usePageHelp(INCIDENTS_HELP);

  useEffect(() => {
    let active = true;
    client.incidents
      .listIncidents({
        filter: {
          statuses: filter.status ? [filter.status as IncidentStatus] : [],
          severities: filter.severity
            ? [filter.severity as IncidentSeverity]
            : [],
          range: null,
        },
      })
      .then(
        found => {
          if (!active) return;
          setRows(bySeverity(found));
          setPage(0);
          setListError(undefined);
          setState('ready');
        },
        (error: unknown) => {
          if (!active) return;
          setListError(apiErrorMessage(error, t));
          setState('error');
        }
      );
    return () => {
      active = false;
    };
  }, [client, filter, attempt, t]);

  // Opening an incident moves focus to its heading, for keyboard and screen reader users.
  useEffect(() => {
    if (openId) detailHeading.current?.focus();
  }, [openId]);

  const find = (event: FormEvent) => {
    event.preventDefault();
    setState('loading');
    setFilter(picked);
  };

  const saved = (incident: IncidentView) => {
    setRows(current => withSaved(current, incident));
    setOpen(incident);
  };

  const columns: TableColumn<IncidentView>[] = [
    {
      id: 'name',
      header: t('incidents.list.name'),
      cell: row => row.name,
      rowHeader: true,
    },
    {
      id: 'severity',
      header: t('incidents.list.severity'),
      cell: row => (
        <StatusBadge
          tone={severityTone(row.severity)}
          label={t(severityKey(row.severity))}
        />
      ),
    },
    {
      id: 'kind',
      header: t('incidents.list.kind'),
      cell: row => t(kindKey(row.kind)),
    },
    {
      id: 'status',
      header: t('incidents.list.status'),
      cell: row => (
        <StatusBadge
          tone={statusTone(row.status)}
          label={t(statusKey(row.status))}
        />
      ),
    },
    {
      id: 'when',
      header: t('incidents.list.when'),
      cell: row => {
        const at = new Date(row.occurredAt);
        return `${formatDate(at)} ${formatTime(isoTime(at))}`;
      },
    },
    {
      id: 'where',
      header: t('incidents.list.where'),
      cell: row => row.shiftName ?? row.eventName ?? '',
    },
    {
      id: 'open',
      header: t('incidents.list.openHeader'),
      cell: row => (
        <Button
          icon="chevron"
          iconPosition="end"
          label={t('incidents.list.open', { name: row.name })}
          onClick={() => setOpen(row)}
        />
      ),
    },
  ];

  const pages = pageCount(rows.length);
  return (
    <Page
      title={t('incidents.list.title')}
      intro={t('incidents.list.intro')}
      actions={
        <ButtonLink
          to={REPORT_ROUTE}
          variant="go"
          icon="add"
          label={t('incidents.list.report')}
        />
      }
    >
      <form className="pw-incidents__filter" onSubmit={find} role="search">
        <SelectField
          name="status"
          label={t('incidents.list.filterStatus')}
          value={picked.status}
          onChange={status => setPicked(now => ({ ...now, status }))}
          options={[
            { value: ALL, label: t('incidents.list.allStatuses') },
            ...STATUSES.map(status => ({
              value: status,
              label: t(statusKey(status)),
            })),
          ]}
        />
        <SelectField
          name="severity"
          label={t('incidents.list.filterSeverity')}
          value={picked.severity}
          onChange={severity => setPicked(now => ({ ...now, severity }))}
          options={[
            { value: ALL, label: t('incidents.list.allSeverities') },
            ...SEVERITIES.map(severity => ({
              value: severity,
              label: t(severityKey(severity)),
            })),
          ]}
        />
        <Button type="submit" icon="list" label={t('incidents.list.find')} />
      </form>
      {open && (
        <IncidentDetail
          key={open.incidentId}
          ref={detailHeading}
          client={client}
          incident={open}
          onSaved={saved}
          onClose={() => setOpen(null)}
        />
      )}
      <Table
        caption={t('incidents.list.caption')}
        columns={columns}
        rows={pageOf(rows, page)}
        rowKey={row => row.incidentId}
        state={state}
        emptyMessage={t('incidents.list.empty')}
        errorMessage={listError}
        onRetry={() => {
          setState('loading');
          setAttempt(n => n + 1);
        }}
      />
      {pages > 1 && (
        <nav
          className="pw-incidents__pages"
          aria-label={t('incidents.list.pages')}
        >
          <Button
            icon="back"
            label={t('incidents.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(now => now - 1)}
          />
          <span role="status">
            {t('incidents.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('incidents.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(now => now + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
