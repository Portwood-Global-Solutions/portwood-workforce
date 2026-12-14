import { useEffect, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { CoverageStatus, CoverageView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  CheckboxField,
  StatusBadge,
  Table,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { localTime } from './swapsQueue';

const STATUSES: CoverageStatus[] = ['Open', 'Filled', 'Cancelled', 'Expired'];

const STATUS: Record<CoverageStatus, { key: MessageKey; tone: StatusTone }> = {
  Open: { key: 'swaps.coverage.status.open', tone: 'warning' },
  Filled: { key: 'swaps.coverage.status.filled', tone: 'success' },
  Cancelled: { key: 'swaps.coverage.status.cancelled', tone: 'info' },
  Expired: { key: 'swaps.coverage.status.expired', tone: 'info' },
};

export interface CoverageListProps {
  /** Changes when a new request is sent, so the list loads again. */
  reload: number;
}

/** Cover requests and how far their waves have gone, filtered by status (Open by default). */
export function CoverageList({ reload }: CoverageListProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  const [statuses, setStatuses] = useState<CoverageStatus[]>(['Open']);
  const [retry, setRetry] = useState(0);
  const [rows, setRows] = useState<CoverageView[]>([]);
  const query = JSON.stringify({ statuses, reload, retry });
  const [loaded, setLoaded] = useState<{ query: string; error?: string }>({
    query: '',
  });
  let state: TableState = 'ready';
  if (loaded.query !== query) state = 'loading';
  else if (loaded.error) state = 'error';

  useEffect(() => {
    let active = true;
    client.swaps
      .listCoverage({ filter: { statuses, range: null } })
      .then(found => {
        if (!active) return;
        setRows(found);
        setLoaded({ query });
      })
      .catch((error: unknown) => {
        if (active) setLoaded({ query, error: apiErrorMessage(error, t) });
      });
    return () => {
      active = false;
    };
  }, [client, statuses, query, t]);

  const toggle = (status: CoverageStatus, on: boolean) =>
    setStatuses(prev =>
      STATUSES.filter(s => (s === status ? on : prev.includes(s)))
    );

  const columns: TableColumn<CoverageView>[] = [
    {
      id: 'shift',
      header: t('swaps.coverage.col.shift'),
      rowHeader: true,
      cell: row => row.shiftName,
    },
    {
      id: 'when',
      header: t('swaps.coverage.col.when'),
      cell: row =>
        t('swaps.coverage.whenAt', {
          date: i18n.formatDate(new Date(row.startsAt)),
          time: i18n.formatTime(localTime(row.startsAt)),
        }),
    },
    {
      id: 'spots',
      header: t('swaps.coverage.col.spots'),
      cell: row =>
        t('swaps.coverage.spotsFilled', {
          filled: i18n.formatNumber(row.spotsFilled),
          needed: i18n.formatNumber(row.spotsNeeded),
        }),
    },
    {
      id: 'waves',
      header: t('swaps.coverage.col.waves'),
      align: 'end',
      cell: row => i18n.formatNumber(row.wavesSent),
    },
    {
      id: 'status',
      header: t('swaps.coverage.col.status'),
      cell: row => (
        <StatusBadge
          tone={STATUS[row.status].tone}
          label={t(STATUS[row.status].key)}
        />
      ),
    },
  ];

  return (
    <>
      <fieldset className="pw-swaps-coverage__filters">
        <legend>{t('swaps.coverage.statuses')}</legend>
        {STATUSES.map(status => (
          <CheckboxField
            key={status}
            name={`status${status}`}
            label={t(STATUS[status].key)}
            checked={statuses.includes(status)}
            onChange={on => toggle(status, on)}
          />
        ))}
      </fieldset>
      <Table
        caption={t('swaps.coverage.coverage.caption')}
        columns={columns}
        rows={rows}
        rowKey={row => row.coverageId}
        state={state}
        emptyMessage={t('swaps.coverage.coverage.empty')}
        errorMessage={loaded.error}
        onRetry={() => setRetry(n => n + 1)}
      />
    </>
  );
}
