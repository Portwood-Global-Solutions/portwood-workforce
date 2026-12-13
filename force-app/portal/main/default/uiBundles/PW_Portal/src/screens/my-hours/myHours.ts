import {
  PwApiError,
  type DateRange,
  type HoursStatus,
  type TimeEntryView,
} from '@/api/generated';
import { toIsoDate, type MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { StatusTone } from '@/ui';

/** Lines on one page: short enough for a phone. */
export const PAGE_SIZE = 20;
/** No one gives more hours in a day than it holds; the org's own limit is the service's. */
export const MAX_HOURS = 24;
/** TimeEntryInput.description holds at most 1000 characters. */
export const MAX_WHAT = 1000;

/** January 1 of this year through today. */
export function thisYear(today: Date): DateRange {
  return {
    startDate: `${today.getFullYear()}-01-01`,
    endDate: toIsoDate(today),
  };
}

/** Newest first; ties keep a steady order. */
export function newestFirst(lines: readonly TimeEntryView[]): TimeEntryView[] {
  return [...lines].sort(
    (a, b) =>
      b.workDate.localeCompare(a.workDate) ||
      b.recordId.localeCompare(a.recordId)
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

export function pageOf<Row>(rows: readonly Row[], page: number): Row[] {
  return rows.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
}

/** Each status in words and an icon, never color alone. */
export const STATUS: Record<
  HoursStatus,
  { tone: StatusTone; key: MessageKey }
> = {
  Approved: { tone: 'success', key: 'hours.mine.status.approved' },
  Pending: { tone: 'info', key: 'hours.mine.status.pending' },
  Rejected: { tone: 'danger', key: 'hours.mine.status.rejected' },
};

/** A failed call means "sign in again" when the session is gone. */
export function isSignedOut(error: unknown): boolean {
  return (
    error instanceof PwApiError && error.labelKey === 'PW_Error_Not_Authorized'
  );
}

/** The plain words for a failed call. */
export function failureKey(error: unknown): MessageKey {
  const key =
    error instanceof PwApiError ? keyByCustomLabel[error.labelKey] : undefined;
  return key ?? 'shared.error.unexpected';
}

export interface AddAnswers {
  workDate: string;
  hours: string;
  what: string;
}

/** Problems by field, or for the whole form. */
export type AddProblems = Partial<
  Record<keyof AddAnswers | 'form', MessageKey>
>;

/** The checks the form makes before it sends anything. */
export function checkAnswers(answers: AddAnswers, today: Date): AddProblems {
  const problems: AddProblems = {};
  const hours = Number(answers.hours);
  if (!answers.workDate) problems.workDate = 'hours.mine.add.needDate';
  else if (answers.workDate > toIsoDate(today))
    problems.workDate = 'hours.mine.add.future';
  if (!answers.hours.trim() || !Number.isFinite(hours) || hours <= 0)
    problems.hours = 'hours.mine.add.needHours';
  else if (hours > MAX_HOURS) problems.hours = 'hours.error.hoursTooHigh';
  if (!answers.what.trim()) problems.what = 'hours.mine.add.needWhat';
  return problems;
}

/** Where a server error shows on the form. */
export function problemsFor(error: unknown): AddProblems {
  const key = failureKey(error);
  if (key === 'hours.error.hoursTooHigh') return { hours: key };
  return { form: key };
}
