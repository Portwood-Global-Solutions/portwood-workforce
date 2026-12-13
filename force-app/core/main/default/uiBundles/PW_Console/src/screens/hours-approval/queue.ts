import type {
  HoursApprovalItem,
  HoursQueueFilter,
  RecordResult,
} from '@/api/generated';

/** Lines per page: short enough to scan, long enough to approve a week at once. */
export const PAGE_SIZE = 25;

export const SORT_KEYS = [
  'dateNewest',
  'dateOldest',
  'person',
  'hoursMost',
] as const;
export type SortKey = (typeof SORT_KEYS)[number];

export interface FilterAnswers {
  programId: string;
  from: string;
  to: string;
  flaggedOnly: boolean;
}

export const EMPTY_FILTER: FilterAnswers = {
  programId: '',
  from: '',
  to: '',
  flaggedOnly: false,
};

/** True when both dates are given and the last day comes first. */
export function datesOutOfOrder(filter: FilterAnswers): boolean {
  return Boolean(filter.from && filter.to && filter.to < filter.from);
}

/** The filter the service takes. A one-sided date range uses the same day for both ends. */
export function toQueueFilter(filter: FilterAnswers): HoursQueueFilter {
  const start = filter.from || filter.to;
  const end = filter.to || filter.from;
  return {
    programIds: filter.programId ? [filter.programId] : [],
    range: start && end ? { startDate: start, endDate: end } : null,
    shiftId: null,
    flaggedOnly: filter.flaggedOnly,
  };
}

const byName = (a: HoursApprovalItem, b: HoursApprovalItem) =>
  a.contactName.localeCompare(b.contactName);

const COMPARE: Record<
  SortKey,
  (a: HoursApprovalItem, b: HoursApprovalItem) => number
> = {
  dateNewest: (a, b) => b.workDate.localeCompare(a.workDate) || byName(a, b),
  dateOldest: (a, b) => a.workDate.localeCompare(b.workDate) || byName(a, b),
  person: (a, b) => byName(a, b) || b.workDate.localeCompare(a.workDate),
  hoursMost: (a, b) => b.hours - a.hours || byName(a, b),
};

/** A sorted copy; ties fall back to the record Id so the order never jumps. */
export function sortItems(
  items: HoursApprovalItem[],
  sort: SortKey
): HoursApprovalItem[] {
  return [...items].sort(
    (a, b) => COMPARE[sort](a, b) || a.recordId.localeCompare(b.recordId)
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The lines on one page, counting pages from 1. */
export function pageOf<T>(items: T[], page: number): T[] {
  return items.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
}

export interface DecisionSummary {
  succeeded: string[];
  failed: number;
  /** The label key of the first failure, for its plain message. */
  errorKey: string | null;
}

/** What a decision did, line by line. */
export function summarize(results: RecordResult[]): DecisionSummary {
  const succeeded = results
    .filter(result => result.success && result.recordId)
    .map(result => result.recordId as string);
  const failures = results.filter(result => !result.success);
  return {
    succeeded,
    failed: failures.length,
    errorKey: failures.find(result => result.errorKey)?.errorKey ?? null,
  };
}
