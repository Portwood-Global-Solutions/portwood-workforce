// Impact report (IMP-004): the pure pieces of the screen, kept apart so the
// tests can check them without drawing anything.
import {
  PwApiError,
  type ExportFormat,
  type ImpactReportQuery,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { parseLocalDate, toIsoDate, type MessageKey } from '@/i18n';

export const IMPACT_REPORT_HELP = 'make-an-impact-report-for-funders';
export const GRANT_MAX = 120;

export type Period = 'lastMonth' | 'thisYear' | 'lastYear' | 'custom';
export const PERIODS: Period[] = [
  'lastMonth',
  'thisYear',
  'lastYear',
  'custom',
];

/** The answers of the report filters. */
export interface Filters {
  period: Period;
  startDate: string;
  endDate: string;
  programId: string;
  grantName: string;
}

/** The first and last day of a quick period, counted from today. */
export function periodRange(
  period: Exclude<Period, 'custom'>,
  today: Date
): { startDate: string; endDate: string } {
  const year = today.getFullYear();
  if (period === 'thisYear') {
    return {
      startDate: toIsoDate(new Date(year, 0, 1)),
      endDate: toIsoDate(today),
    };
  }
  if (period === 'lastYear') {
    return {
      startDate: toIsoDate(new Date(year - 1, 0, 1)),
      endDate: toIsoDate(new Date(year - 1, 11, 31)),
    };
  }
  const month = today.getMonth();
  return {
    startDate: toIsoDate(new Date(year, month - 1, 1)),
    endDate: toIsoDate(new Date(year, month, 0)),
  };
}

/** Last month: the report funders ask for most. */
export function defaultFilters(today: Date): Filters {
  return {
    period: 'lastMonth',
    ...periodRange('lastMonth', today),
    programId: '',
    grantName: '',
  };
}

/** The same filters with a new period; Pick dates keeps the dates already there. */
export function withPeriod(
  filters: Filters,
  period: Period,
  today: Date
): Filters {
  return period === 'custom'
    ? { ...filters, period }
    : { ...filters, period, ...periodRange(period, today) };
}

export function toQuery(f: Filters): ImpactReportQuery {
  return {
    range: { startDate: f.startDate, endDate: f.endDate },
    programIds: f.programId ? [f.programId] : [],
    grantName: f.grantName.trim() || null,
  };
}

/** A problem to show: on one field, or above the report when field is left out. */
export interface Problem {
  field?: string;
  key: MessageKey;
}

/** The checks the filters make before the service is called. */
export function checkFilters(f: Filters): Problem[] {
  const problems: Problem[] = [];
  const start = parseLocalDate(f.startDate);
  const end = parseLocalDate(f.endDate);
  if (!start)
    problems.push({ field: 'startDate', key: 'common.error.required' });
  if (!end) problems.push({ field: 'endDate', key: 'common.error.required' });
  if (start && end && end < start)
    problems.push({ field: 'endDate', key: 'shared.error.validation' });
  if (f.grantName.trim().length > GRANT_MAX)
    problems.push({ field: 'grantName', key: 'common.error.tooLong' });
  return problems;
}

/** A failure in plain words. A refused period shows on the dates. */
export function problemFromError(error: unknown): Problem {
  const labelKey = error instanceof PwApiError ? error.labelKey : '';
  const key = keyByCustomLabel[labelKey] ?? 'common.error.generic';
  return labelKey === 'PW_Error_Validation'
    ? { field: 'endDate', key }
    : { key };
}

/** The button words for each file the screen makes. */
export const FILE_BUTTONS: { format: ExportFormat; key: MessageKey }[] = [
  { format: 'Csv', key: 'impactReport.files.csv' },
  { format: 'Pdf', key: 'impactReport.files.pdf' },
  { format: 'Word', key: 'impactReport.files.word' },
];

/**
 * Where a saved file opens. The service answers an org path; the Console runs
 * on its own host, so an org path goes to the org's Lightning host.
 */
export function fileHref(
  downloadUrl: string,
  orgUrl: string | undefined
): string {
  if (/^https:\/\//i.test(downloadUrl)) return downloadUrl;
  const base = (orgUrl ?? '').replace(/\/+$/, '');
  return `${base}${downloadUrl.startsWith('/') ? '' : '/'}${downloadUrl}`;
}
