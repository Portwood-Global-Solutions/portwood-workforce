import type { ImpactReport, ImpactRow } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  ButtonLink,
  Heading,
  Notice,
  StatTile,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';

/** The report on the page: hours, people, the value of their time, and the outcomes. */
export function ReportResult({ report }: { report: ImpactReport }) {
  const { t, formatNumber, formatDate } = useI18n();
  const columns: TableColumn<ImpactRow>[] = [
    {
      id: 'metric',
      header: t('impactReport.result.metric'),
      cell: r => r.metricName,
      rowHeader: true,
    },
    {
      id: 'program',
      header: t('impactReport.result.program'),
      cell: r => r.programName || t('impactReport.result.everyProgram'),
    },
    {
      id: 'amount',
      header: t('impactReport.result.amount'),
      align: 'end',
      cell: r =>
        r.suppressed ? (
          <StatusBadge tone="info" label={t('impactReport.result.hidden')} />
        ) : (
          t('impactReport.result.amountUnit', {
            amount: formatNumber(r.value),
            unit: r.unit,
          })
        ),
    },
  ];

  return (
    <section className="pw-impact-report__result" aria-live="polite">
      <Heading level={2}>
        {t('impactReport.result.title', {
          start: formatDate(report.range.startDate),
          end: formatDate(report.range.endDate),
        })}
      </Heading>
      <div className="pw-impact-report__tiles">
        <StatTile
          icon="clock"
          label={t('impactReport.result.hours')}
          value={formatNumber(report.hours)}
        />
        <StatTile
          icon="people"
          label={t('impactReport.result.people')}
          value={formatNumber(report.unduplicatedVolunteers)}
        />
        <StatTile
          icon="celebrate"
          label={t('impactReport.result.value')}
          value={formatNumber(report.valueOfTime)}
          detail={t('impactReport.result.rate', {
            rate: formatNumber(report.hourlyRate),
          })}
        />
      </div>
      <Table
        caption={t('impactReport.result.outcomes', {
          count: formatNumber(report.rows.length),
        })}
        columns={columns}
        rows={report.rows}
        rowKey={r => `${r.metricName}|${r.programName ?? ''}`}
        emptyMessage={t('impactReport.result.noOutcomes')}
        emptyAction={
          <ButtonLink
            variant="plain"
            to="/impact/metrics"
            icon="list"
            label={t('impactReport.result.metrics')}
          />
        }
      />
      {report.suppressedGroups > 0 && (
        <Notice
          tone="info"
          role="status"
          title={t('impactReport.result.hiddenNote', {
            count: report.suppressedGroups,
          })}
        />
      )}
    </section>
  );
}
