// Impact metrics (IMP-003): the pure pieces of the screen, kept apart so the
// tests can check them without drawing anything.
import {
  PwApiError,
  type ImpactEntryInput,
  type ImpactMetricDraft,
  type ImpactMetricView,
  type RecordResult,
  type ShiftView,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { toIsoDate, type MessageKey } from '@/i18n';

export const IMPACT_METRICS_ROUTE = '/impact/metrics';
export const IMPACT_METRICS_HELP = 'choose-what-impact-to-count';
export const METRICS_PAGE_SIZE = 25;
/** The shift picker offers shifts from this many days back. */
export const SHIFT_DAYS_BACK = 30;
export const NAME_MAX = 80;
export const UNIT_MAX = 40;

/** The metrics by name, the way people look for them. */
export function sortMetrics(metrics: ImpactMetricView[]): ImpactMetricView[] {
  return [...metrics].sort((a, b) =>
    a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
  );
}

/** The metrics that can still be logged, by name. */
export function activeMetrics(metrics: ImpactMetricView[]): ImpactMetricView[] {
  return sortMetrics(metrics.filter(m => m.active));
}

/** The same metric, saved again with Active turned on or off. Nothing else changes. */
export function withActive(
  metric: ImpactMetricView,
  active: boolean
): ImpactMetricDraft {
  return {
    metricId: metric.metricId,
    name: metric.name,
    unit: metric.unit,
    programId: metric.programId ?? null,
    description: metric.description ?? null,
    showOnPortal: metric.showOnPortal,
    active,
  };
}

/** The answers of the new metric form. */
export interface MetricAnswers {
  name: string;
  unit: string;
  programId: string;
  showOnPortal: boolean;
}

export function toMetricDraft(a: MetricAnswers): ImpactMetricDraft {
  return {
    name: a.name.trim(),
    unit: a.unit.trim(),
    programId: a.programId || null,
    showOnPortal: a.showOnPortal,
    active: true,
  };
}

/** The answers of the Log impact form. */
export interface LogAnswers {
  metricId: string;
  shiftId: string;
  amount: string;
  entryDate: string;
}

export function toEntry(a: LogAnswers): ImpactEntryInput {
  return {
    metricId: a.metricId,
    shiftId: a.shiftId || null,
    value: Number(a.amount.trim()),
    entryDate: a.entryDate,
  };
}

/** A problem to show on a form: on one field, or above the buttons when field is left out. */
export interface Problem {
  field?: string;
  key: MessageKey;
}

const FIELD_FOR_ERROR: Record<string, string> = {
  PW_Error_Imp_Negative_Value: 'amount',
  PW_Error_Imp_Metric_Inactive: 'metricId',
};

/** A service answer in plain words, on the field that fixes it. */
export function problemFor(labelKey: string | null | undefined): Problem {
  const key =
    (labelKey && keyByCustomLabel[labelKey]) || 'common.error.generic';
  const field = labelKey ? FIELD_FOR_ERROR[labelKey] : undefined;
  return field ? { field, key } : { key };
}

/** Any failure in plain words: a service answer keeps its words, anything else is generic. */
export function problemFromError(error: unknown): Problem {
  return problemFor(error instanceof PwApiError ? error.labelKey : null);
}

/** The first refused entry of a logImpact answer, or null when every entry was saved. */
export function refusedEntry(results: RecordResult[]): Problem | null {
  const refused = results.find(r => !r.success);
  return refused ? problemFor(refused.errorKey) : null;
}

/** The checks the form makes before it calls the service. */
export function checkMetric(a: MetricAnswers): Problem[] {
  const problems: Problem[] = [];
  if (!a.name.trim())
    problems.push({ field: 'name', key: 'common.error.required' });
  else if (a.name.trim().length > NAME_MAX)
    problems.push({ field: 'name', key: 'common.error.tooLong' });
  if (!a.unit.trim())
    problems.push({ field: 'unit', key: 'common.error.required' });
  else if (a.unit.trim().length > UNIT_MAX)
    problems.push({ field: 'unit', key: 'common.error.tooLong' });
  return problems;
}

export function checkEntry(a: LogAnswers): Problem[] {
  const problems: Problem[] = [];
  if (!a.metricId)
    problems.push({ field: 'metricId', key: 'common.error.pickOne' });
  const amount = a.amount.trim();
  if (!amount) problems.push({ field: 'amount', key: 'common.error.required' });
  else if (!Number.isFinite(Number(amount)))
    problems.push({ field: 'amount', key: 'common.error.number' });
  else if (Number(amount) < 0)
    problems.push({ field: 'amount', key: 'impact.error.negativeValue' });
  if (!a.entryDate)
    problems.push({ field: 'entryDate', key: 'common.error.required' });
  return problems;
}

/** The days the shift picker covers: the last SHIFT_DAYS_BACK days through today. */
export function shiftRange(today: Date): {
  startDate: string;
  endDate: string;
} {
  const start = new Date(today);
  start.setDate(start.getDate() - SHIFT_DAYS_BACK);
  return { startDate: toIsoDate(start), endDate: toIsoDate(today) };
}

/** Shifts that have started, newest first, for the picker. */
export function pastShifts(shifts: ShiftView[], now: Date): ShiftView[] {
  return shifts
    .filter(s => new Date(s.startsAt).getTime() <= now.getTime())
    .sort(
      (a, b) => new Date(b.startsAt).getTime() - new Date(a.startsAt).getTime()
    );
}

/** The local day a shift starts on. */
export function shiftDay(shift: ShiftView): string {
  return toIsoDate(new Date(shift.startsAt));
}
