import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import type {
  ConsoleClient,
  PayoutBatchStatus,
  PayoutBatchView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import { APPROVE_HELP } from './approveHelp';
import { BATCH_STATUS, batchRoute, money, STIPENDS_ROUTE } from './stipends';
import './stipends.css';

type Show = 'draft' | 'all';

const STATUSES: Record<Show, PayoutBatchStatus[]> = {
  draft: ['Draft'],
  all: [],
};

/** Payout batches (#/stipends/batches), newest first, the ones not sent yet by default (PRV-018, A45). */
export function PayoutBatchesScreen({ client }: { client: ConsoleClient }) {
  const { t, formatDate } = useI18n();
  const [show, setShow] = useState<Show>('draft');
  const [rows, setRows] = useState<PayoutBatchView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [attempt, setAttempt] = useState(0);
  usePageHelp(APPROVE_HELP, 1);

  useEffect(() => {
    let live = true;
    client.providerSlots
      .listPayoutBatches({ statuses: STATUSES[show] })
      .then(batches => {
        if (!live) return;
        setRows(batches);
        setState('ready');
      })
      .catch(() => {
        if (live) setState('error');
      });
    return () => {
      live = false;
    };
  }, [client, show, attempt]);

  const columns: TableColumn<PayoutBatchView>[] = [
    {
      id: 'period',
      header: t('stipendsScreen.batches.period'),
      rowHeader: true,
      cell: batch => (
        <Link to={batchRoute(batch.batchId, batch.overYearLimit)}>
          {t('stipendsScreen.batches.periodValue', {
            start: formatDate(batch.range.startDate),
            end: formatDate(batch.range.endDate),
          })}
        </Link>
      ),
    },
    {
      id: 'payouts',
      header: t('stipendsScreen.batches.payouts'),
      align: 'end',
      cell: batch => batch.payouts,
    },
    {
      id: 'total',
      header: t('stipendsScreen.batches.total'),
      align: 'end',
      cell: batch => money(batch.total),
    },
    {
      id: 'held',
      header: t('stipendsScreen.batches.held'),
      align: 'end',
      cell: batch => batch.overYearLimit,
    },
    {
      id: 'status',
      header: t('stipendsScreen.batches.status'),
      cell: batch => (
        <StatusBadge
          tone={BATCH_STATUS[batch.status].tone}
          label={t(BATCH_STATUS[batch.status].key)}
        />
      ),
    },
  ];

  return (
    <Page
      title={t('stipendsScreen.batches.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="check"
      intro={t('stipendsScreen.batches.intro')}
    >
      <div className="pw-stipends__toolbar">
        <SelectField
          name="show"
          label={t('stipendsScreen.batches.show')}
          value={show}
          onChange={value => {
            setState('loading');
            setShow(value === 'all' ? 'all' : 'draft');
          }}
          options={[
            { value: 'draft', label: t('stipendsScreen.batches.showDraft') },
            { value: 'all', label: t('stipendsScreen.batches.showAll') },
          ]}
        />
      </div>
      <Table
        caption={t('stipendsScreen.batches.caption')}
        columns={columns}
        rows={rows}
        rowKey={batch => batch.batchId}
        state={state}
        emptyMessage={t('stipendsScreen.batches.empty')}
        onRetry={() => {
          setState('loading');
          setAttempt(n => n + 1);
        }}
      />
      <Link to={STIPENDS_ROUTE}>{t('stipendsScreen.batch.back')}</Link>
    </Page>
  );
}
