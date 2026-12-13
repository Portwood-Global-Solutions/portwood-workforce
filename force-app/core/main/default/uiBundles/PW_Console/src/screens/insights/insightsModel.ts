import type {
  DateRange,
  InsightsQuery,
  MetricKey,
  MetricUnit,
  QuestionItem,
} from '@/api/generated';
import type { MessageKey, Translator } from '@/i18n';

/** Every number the Insights page can show, in menu order. */
export const METRIC_KEYS: MetricKey[] = [
  'Active People',
  'Hours',
  'Shifts Filled',
  'Fill Rate',
  'No-Show Rate',
  'New People',
  'Lapsed People',
  'Retention Rate',
];

/** The catalog key of each number's name (the same keys INS-002 sends on tiles). */
export const METRIC_LABELS: Record<MetricKey, MessageKey> = {
  'Active People': 'insights.metric.activePeople',
  Hours: 'insights.metric.hours',
  'Shifts Filled': 'insights.metric.shiftsFilled',
  'Fill Rate': 'insights.metric.fillRate',
  'No-Show Rate': 'insights.metric.noShowRate',
  'New People': 'insights.metric.newPeople',
  'Lapsed People': 'insights.metric.lapsedPeople',
  'Retention Rate': 'insights.metric.retentionRate',
};

export const MONTH_CHOICES = [3, 6, 12] as const;
export type MonthChoice = (typeof MONTH_CHOICES)[number];

export const MONTH_LABELS: Record<MonthChoice, MessageKey> = {
  3: 'insights.filter.months3',
  6: 'insights.filter.months6',
  12: 'insights.filter.months12',
};

/** Questions per page in Ask a question. */
export const QUESTION_PAGE_SIZE = 25;

/** A date as YYYY-MM-DD, from its local parts. */
export function isoDay(date: Date): string {
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${date.getFullYear()}-${month}-${day}`;
}

/** The first day of the month `months - 1` months back, through today. */
export function lastMonths(months: number, today: Date): DateRange {
  const start = new Date(today.getFullYear(), today.getMonth() - months + 1, 1);
  return { startDate: isoDay(start), endDate: isoDay(today) };
}

/** Monday to Sunday of the week before this one. */
export function lastWeek(today: Date): DateRange {
  const sinceMonday = (today.getDay() + 6) % 7;
  const monday = new Date(
    today.getFullYear(),
    today.getMonth(),
    today.getDate() - sinceMonday - 7
  );
  const sunday = new Date(
    monday.getFullYear(),
    monday.getMonth(),
    monday.getDate() + 6
  );
  return { startDate: isoDay(monday), endDate: isoDay(sunday) };
}

/** The filters as the service takes them: one number, by month. */
export function insightsQuery(
  metric: MetricKey,
  months: number,
  today: Date
): InsightsQuery {
  return {
    range: lastMonths(months, today),
    programIds: [],
    chapterId: null,
    metricKeys: [metric],
    granularity: 'Month',
  };
}

/** A value in its unit, in the user's language. */
export function formatValue(
  value: number,
  unit: MetricUnit,
  i18n: Translator
): string {
  const shown = i18n.formatNumber(value);
  if (unit === 'Percent')
    return i18n.t('insights.value.percent', { value: shown });
  if (unit === 'Hours') return i18n.t('insights.value.hours', { value: shown });
  return shown;
}

/** "January 2027" for a period that starts on 2027-01-01. */
export function formatMonth(periodStart: string, i18n: Translator): string {
  const [year, month] = periodStart.split('-').map(Number);
  return new Intl.DateTimeFormat(i18n.locale, {
    month: 'long',
    year: 'numeric',
  }).format(new Date(year ?? 1970, (month ?? 1) - 1, 1));
}

/** A question's words, or its key when the catalog does not know it. */
export function questionText(item: QuestionItem, i18n: Translator): string {
  return i18n.has(item.labelKey) ? i18n.t(item.labelKey) : item.questionKey;
}

/** Questions in a steady order: by their words, then by key. */
export function sortQuestions(
  items: QuestionItem[],
  i18n: Translator
): QuestionItem[] {
  return [...items].sort(
    (a, b) =>
      questionText(a, i18n).localeCompare(questionText(b, i18n), i18n.locale) ||
      a.questionKey.localeCompare(b.questionKey)
  );
}
