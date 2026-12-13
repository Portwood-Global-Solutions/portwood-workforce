import { useEffect, useMemo, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { FileLink, InsightsResult, MetricKey } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  SelectField,
  StatTile,
  usePageHelp,
} from '@/ui';
import {
  formatValue,
  insightsQuery,
  METRIC_KEYS,
  METRIC_LABELS,
  MONTH_CHOICES,
  MONTH_LABELS,
  type MonthChoice,
} from './insightsModel';
import { QuestionsPanel } from './QuestionsPanel';
import { TrendView } from './TrendView';
import './insights.css';

export const INSIGHTS_HELP = 'read-your-volunteer-numbers';

/** The answer for one set of filters; while `key` differs from the filters on show, the page is loading. */
interface Loaded {
  key: string;
  result?: InsightsResult;
  error?: string;
}

/** The CSV for one set of filters; a change of filters hides it. */
type CsvState =
  | { key: string; status: 'working' }
  | { key: string; status: 'ready'; file: FileLink }
  | { key: string; status: 'failed'; message: string };

/** Whether this user may rebuild snapshots: only admins may read Setup status. */
function useMayRebuild(): boolean {
  const client = useConsoleClient();
  const [may, setMay] = useState(false);
  useEffect(() => {
    let active = true;
    client.setup
      .getSetupStatus()
      .then(() => active && setMay(true))
      .catch(() => active && setMay(false));
    return () => {
      active = false;
    };
  }, [client]);
  return may;
}

/** The Insights page: one number by month, a CSV of it, and ready-made questions. */
export function InsightsScreen({ today = new Date() }: { today?: Date }) {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  usePageHelp(INSIGHTS_HELP);
  const mayRebuild = useMayRebuild();
  const [metric, setMetric] = useState<MetricKey>('Active People');
  const [months, setMonths] = useState<MonthChoice>(12);
  const [loaded, setLoaded] = useState<Loaded>({ key: '' });
  const [csvState, setCsv] = useState<CsvState | null>(null);
  const [asking, setAsking] = useState(false);
  const day = today.toDateString();
  const query = useMemo(
    () => insightsQuery(metric, months, new Date(day)),
    [metric, months, day]
  );
  const key = JSON.stringify(query);
  const loading = loaded.key !== key;
  const csv = csvState?.key === key ? csvState : null;

  useEffect(() => {
    let active = true;
    const asked = JSON.stringify(query);
    client.insights
      .getInsights({ query })
      .then(result => active && setLoaded({ key: asked, result }))
      .catch(
        (error: unknown) =>
          active && setLoaded({ key: asked, error: apiErrorMessage(error, t) })
      );
    return () => {
      active = false;
    };
  }, [client, query, t]);

  const download = () => {
    setCsv({ key, status: 'working' });
    client.insights
      .exportInsightsCsv({ query })
      .then(file => setCsv({ key, status: 'ready', file }))
      .catch((error: unknown) =>
        setCsv({ key, status: 'failed', message: apiErrorMessage(error, t) })
      );
  };

  const result = loading ? null : loaded.result;
  const points = (result?.trend ?? []).filter(p => p.metricKey === metric);
  const tiles = (result?.tiles ?? []).filter(tile => tile.metricKey === metric);

  return (
    <Page
      title={t('insights.page.title')}
      intro={t('insights.page.intro')}
      actions={
        mayRebuild ? (
          <ButtonLink
            to="/insights/rebuild"
            icon="repeat"
            label={t('insights.rebuild.open')}
          />
        ) : undefined
      }
    >
      <fieldset className="pw-insights__filters">
        <legend>{t('insights.filter.title')}</legend>
        <SelectField
          name="metric"
          label={t('insights.filter.metric')}
          hint={t('insights.filter.metricHint')}
          value={metric}
          onChange={value => setMetric(value as MetricKey)}
          options={METRIC_KEYS.map(key => ({
            value: key,
            label: t(METRIC_LABELS[key]),
          }))}
        />
        <SelectField
          name="months"
          label={t('insights.filter.months')}
          value={String(months)}
          onChange={value => setMonths(Number(value) as MonthChoice)}
          options={MONTH_CHOICES.map(choice => ({
            value: String(choice),
            label: t(MONTH_LABELS[choice]),
          }))}
        />
      </fieldset>

      {!loading && loaded.error && (
        <Notice tone="danger" role="alert">
          <p>{loaded.error}</p>
        </Notice>
      )}

      <div className="pw-insights__tiles">
        {tiles.map(tile => (
          <StatTile
            key={tile.metricKey}
            label={
              i18n.has(tile.labelKey)
                ? t(tile.labelKey)
                : t(METRIC_LABELS[tile.metricKey])
            }
            value={
              tile.suppressed || tile.value == null
                ? t('insights.tile.suppressed')
                : formatValue(tile.value, tile.unit, i18n)
            }
            detail={
              tile.previousValue == null
                ? undefined
                : t('insights.tile.previous', {
                    value: formatValue(tile.previousValue, tile.unit, i18n),
                  })
            }
          />
        ))}
      </div>

      <TrendView
        metric={metric}
        points={points}
        unit={tiles[0]?.unit ?? 'Count'}
        loading={loading}
      />

      <div className="pw-insights__actions">
        <Button
          icon="upload"
          label={t('insights.csv.download')}
          busy={csv?.status === 'working'}
          busyLabel={t('insights.csv.working')}
          onClick={download}
        />
        <Button
          icon="help"
          label={t('insights.ask.title')}
          aria-expanded={asking}
          onClick={() => setAsking(open => !open)}
        />
      </div>
      {csv?.status === 'ready' && (
        <Notice tone="success">
          <p>{t('insights.csv.ready', { name: csv.file.fileName })}</p>
          <a href={csv.file.downloadUrl} target="_blank" rel="noreferrer">
            {t('insights.csv.open')}
          </a>
        </Notice>
      )}
      {csv?.status === 'failed' && (
        <Notice tone="danger" role="alert">
          <p>{csv.message}</p>
        </Notice>
      )}

      {asking && <QuestionsPanel query={query} />}
    </Page>
  );
}
