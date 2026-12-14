import { useCallback, useEffect, useState } from 'react';
import type { ConsoleClient, ImpactMetricView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  HowItWorks,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  useToast,
  type TableColumn,
  type TableState,
} from '@/ui';
import { LogImpactDialog } from './LogImpactDialog';
import { MetricDialog } from './MetricDialog';
import {
  IMPACT_METRICS_HELP,
  METRICS_PAGE_SIZE,
  problemFromError,
  sortMetrics,
  withActive,
} from './impactMetrics';
import './impact-metrics.css';

/**
 * Impact metrics (#/impact/metrics): what the org counts, a page at a time,
 * with New metric, Log impact, and Retire. A metric is never deleted: retiring
 * it keeps its entries in every report.
 */
export function ImpactMetricsScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const toast = useToast();
  usePageHelp(IMPACT_METRICS_HELP);
  const [rows, setRows] = useState<ImpactMetricView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  const [adding, setAdding] = useState(false);
  const [logging, setLogging] = useState(false);
  const [changing, setChanging] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    client.impact.listMetrics().then(
      found => {
        if (!active) return;
        setRows(sortMetrics(found));
        setState('ready');
      },
      () => active && setState('error')
    );
    return () => {
      active = false;
    };
  }, [client, attempt]);

  const reload = useCallback(() => setAttempt(n => n + 1), []);
  const retry = () => {
    setState('loading');
    reload();
  };

  const setActive = async (metric: ImpactMetricView, active: boolean) => {
    setChanging(metric.metricId);
    try {
      await client.impact.saveMetric({ draft: withActive(metric, active) });
      toast.show({
        tone: 'success',
        message: t(
          active ? 'impactMetrics.restore.done' : 'impactMetrics.retire.done',
          { name: metric.name }
        ),
      });
      reload();
    } catch (error) {
      toast.show({ tone: 'danger', message: t(problemFromError(error).key) });
    } finally {
      setChanging(null);
    }
  };

  const pages = Math.max(1, Math.ceil(rows.length / METRICS_PAGE_SIZE));
  const current = Math.min(page, pages - 1);
  const shown = rows.slice(
    current * METRICS_PAGE_SIZE,
    (current + 1) * METRICS_PAGE_SIZE
  );

  const columns: TableColumn<ImpactMetricView>[] = [
    {
      id: 'name',
      header: t('impactMetrics.list.name'),
      cell: m => m.name,
      rowHeader: true,
    },
    { id: 'unit', header: t('impactMetrics.list.unit'), cell: m => m.unit },
    {
      id: 'program',
      header: t('impactMetrics.list.program'),
      cell: m => m.programName || t('impactMetrics.list.everyProgram'),
    },
    {
      id: 'status',
      header: t('impactMetrics.list.status'),
      cell: m =>
        m.active ? (
          <StatusBadge
            tone="success"
            label={t('impactMetrics.status.active')}
          />
        ) : (
          <StatusBadge tone="info" label={t('impactMetrics.status.retired')} />
        ),
    },
    {
      id: 'total',
      header: t('impactMetrics.list.total'),
      cell: m => formatNumber(m.totalThisYear),
      align: 'end',
    },
    {
      id: 'entries',
      header: t('impactMetrics.list.entries'),
      cell: m => formatNumber(m.entryCount),
      align: 'end',
    },
    {
      id: 'actions',
      header: t('impactMetrics.list.actions'),
      cell: m => (
        <Button
          icon={m.active ? 'stop' : 'retry'}
          label={t(
            m.active
              ? 'impactMetrics.retire.short'
              : 'impactMetrics.restore.short'
          )}
          aria-label={t(
            m.active
              ? 'impactMetrics.retire.button'
              : 'impactMetrics.restore.button',
            { name: m.name }
          )}
          busy={changing === m.metricId}
          busyLabel={t('impactMetrics.form.saving')}
          onClick={() => void setActive(m, !m.active)}
        />
      ),
    },
  ];

  const actions = (
    <>
      <Button
        icon="add"
        label={t('impactMetrics.list.log')}
        onClick={() => setLogging(true)}
      />
      <Button
        variant="go"
        icon="add"
        label={t('impactMetrics.list.new')}
        onClick={() => setAdding(true)}
      />
    </>
  );

  return (
    <Page
      title={t('impactMetrics.menu.list')}
      eyebrow={t('console.menu.section.reports')}
      icon="list"
      intro={t('impactMetrics.list.intro')}
      actions={actions}
    >
      <HowItWorks
        title={t('impactMetrics.how.title')}
        steps={[
          t('impactMetrics.how.new'),
          t('impactMetrics.how.program'),
          t('impactMetrics.how.log'),
        ]}
      />
      <Table
        caption={t('impactMetrics.list.caption', {
          count: formatNumber(rows.length),
        })}
        columns={columns}
        rows={shown}
        rowKey={m => m.metricId}
        state={state}
        emptyMessage={t('impactMetrics.list.empty')}
        emptyAction={
          <Button
            icon="add"
            label={t('impactMetrics.list.emptyAction')}
            onClick={() => setAdding(true)}
          />
        }
        onRetry={retry}
      />
      {pages > 1 && (
        <nav
          className="pw-impact-pager"
          aria-label={t('impactMetrics.list.pager')}
        >
          <Button
            icon="back"
            label={t('impactMetrics.list.previous')}
            disabled={current === 0}
            onClick={() => setPage(current - 1)}
          />
          <span role="status">
            {t('impactMetrics.list.page', { page: current + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('impactMetrics.list.next')}
            disabled={current >= pages - 1}
            onClick={() => setPage(current + 1)}
          />
        </nav>
      )}
      {adding && (
        <MetricDialog
          client={client}
          open={adding}
          onOpenChange={setAdding}
          onSaved={metric => {
            setAdding(false);
            toast.show({
              tone: 'success',
              message: t('impactMetrics.form.done', { name: metric.name }),
            });
            reload();
          }}
        />
      )}
      {logging && (
        <LogImpactDialog
          client={client}
          open={logging}
          onOpenChange={setLogging}
          metrics={rows}
          onSaved={(metric, amount) => {
            setLogging(false);
            toast.show({
              tone: 'success',
              message: t('impactMetrics.log.done', {
                amount: formatNumber(amount),
                unit: metric.unit,
                name: metric.name,
              }),
            });
            reload();
          }}
        />
      )}
    </Page>
  );
}
