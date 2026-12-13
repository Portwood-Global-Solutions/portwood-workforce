import type { MetricKey, MetricUnit, TrendPoint } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Card, Table, type TableColumn } from '@/ui';
import { formatMonth, formatValue, METRIC_LABELS } from './insightsModel';

export interface TrendViewProps {
  metric: MetricKey;
  points: TrendPoint[];
  unit: MetricUnit;
  loading: boolean;
}

/** Bars for the eye and a table of the same numbers for everyone. */
export function TrendView({ metric, points, unit, loading }: TrendViewProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const sorted = [...points].sort((a, b) =>
    a.periodStart.localeCompare(b.periodStart)
  );
  const top = Math.max(0, ...sorted.map(point => point.value ?? 0));
  const shown = (point: TrendPoint) =>
    point.suppressed || point.value == null
      ? t('insights.trend.hidden')
      : formatValue(point.value, unit, i18n);

  const columns: TableColumn<TrendPoint>[] = [
    {
      id: 'month',
      header: t('insights.trend.month'),
      rowHeader: true,
      cell: point => formatMonth(point.periodStart, i18n),
    },
    {
      id: 'value',
      header: t('insights.trend.value'),
      align: 'end',
      cell: shown,
    },
  ];

  return (
    <Card title={t('insights.trend.title')} icon="calendar">
      {sorted.length > 0 && (
        <div className="pw-insights__bars" aria-hidden="true">
          {sorted.map(point => (
            <div key={point.periodStart} className="pw-insights__bar">
              <span
                className="pw-insights__bar-fill"
                style={{
                  blockSize: `${top > 0 ? Math.round(((point.value ?? 0) / top) * 100) : 0}%`,
                }}
              />
              <span className="pw-insights__bar-label">
                {formatMonth(point.periodStart, i18n)}
              </span>
            </div>
          ))}
        </div>
      )}
      <Table
        caption={t('insights.trend.caption', {
          metric: t(METRIC_LABELS[metric]),
        })}
        columns={columns}
        rows={sorted}
        rowKey={point => point.periodStart}
        state={loading ? 'loading' : 'ready'}
        emptyMessage={t('insights.trend.empty')}
      />
    </Card>
  );
}
