import type {
  AssignmentStatus,
  AssignmentView,
  ComplianceSummary,
  DateRange,
  RequirementStatus,
} from '@/api/generated';
import { PwApiError } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { StatusTone } from '@/ui';

/** Rows on one page of the schedule. */
export const ROWS_PER_PAGE = 20;

/** How far ahead the page looks. */
export const DAYS_AHEAD = 60;

/** The answer that means the portal session is gone. */
const SESSION_GONE = 'PW_Error_Not_Authorized';

/** Bookings the person may still cancel on the page. */
const CANCELLABLE: ReadonlySet<AssignmentStatus> = new Set([
  'Requested',
  'Confirmed',
  'Waitlisted',
]);

/** A local date as yyyy-mm-dd. */
function isoDay(day: Date): string {
  const month = String(day.getMonth() + 1).padStart(2, '0');
  const date = String(day.getDate()).padStart(2, '0');
  return `${day.getFullYear()}-${month}-${date}`;
}

/** Today through DAYS_AHEAD days from now, in the person's own calendar. */
export function upcomingRange(now: Date = new Date()): DateRange {
  const last = new Date(now);
  last.setDate(last.getDate() + DAYS_AHEAD);
  return { startDate: isoDay(now), endDate: isoDay(last) };
}

/** The catalog key for a failed call; plain words for anything unknown. */
export function messageFor(failure: unknown): MessageKey {
  const key =
    failure instanceof PwApiError
      ? keyByCustomLabel[failure.labelKey]
      : undefined;
  return key ?? 'shared.error.unexpected';
}

/** True when a failed call says the person must sign in again. */
export function sessionEnded(failure: unknown): boolean {
  return failure instanceof PwApiError && failure.labelKey === SESSION_GONE;
}

/** Shifts in start order, soonest first. */
export function inStartOrder(
  rows: readonly AssignmentView[]
): AssignmentView[] {
  return [...rows].sort(
    (left, right) => Date.parse(left.startsAt) - Date.parse(right.startsAt)
  );
}

/** One page of rows; pages count from 1. */
export function onePage<Row>(rows: readonly Row[], page: number): Row[] {
  const first = (page - 1) * ROWS_PER_PAGE;
  return rows.slice(first, first + ROWS_PER_PAGE);
}

/** The number of pages, never less than one. */
export function pagesFor(rowCount: number): number {
  return Math.max(1, Math.ceil(rowCount / ROWS_PER_PAGE));
}

/** "Sat, Mar 6, 9:00 AM – 12:00 PM" in the person's language. */
export function whenText(
  row: Pick<AssignmentView, 'startsAt' | 'endsAt'>,
  locale: string
): string {
  const startsAt = new Date(row.startsAt);
  const day = startsAt.toLocaleDateString(locale, {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  });
  const hours = new Intl.DateTimeFormat(locale, {
    hour: 'numeric',
    minute: '2-digit',
  }).formatRange(startsAt, new Date(row.endsAt));
  return `${day}, ${hours}`;
}

/** True when the person may cancel the booking on this page. */
export function canCancel(row: AssignmentView): boolean {
  return CANCELLABLE.has(row.status);
}

/** The words and color of a booking's status. */
export function statusOf(row: AssignmentView): {
  key: MessageKey;
  tone: StatusTone;
} {
  switch (row.status) {
    case 'Confirmed':
      return { key: 'mySchedule.status.confirmed', tone: 'success' };
    case 'Waitlisted':
      return { key: 'mySchedule.status.waitlisted', tone: 'warning' };
    case 'Requested':
      return { key: 'mySchedule.status.requested', tone: 'info' };
    default:
      return { key: 'mySchedule.status.other', tone: 'info' };
  }
}

/** A to-do: something the person still has to do. */
export interface Todo {
  item: RequirementStatus;
  /** The words for the to-do. */
  key: MessageKey;
  /** A portal page that fixes it, or null when only a coordinator can. */
  fixPath: string | null;
  /** The words for the link to that page. */
  fixKey: MessageKey | null;
}

/** Portal pages that fix a requirement, by the service's action key. */
const FIXES: Record<string, { path: string; key: MessageKey }> = {
  signWaiver: { path: '/waivers', key: 'mySchedule.todo.signWaiver' },
  takeCourse: { path: '/training', key: 'mySchedule.todo.takeCourse' },
};

const TODO_WORDS: Partial<Record<RequirementStatus['state'], MessageKey>> = {
  Missing: 'mySchedule.todo.missing',
  Expired: 'mySchedule.todo.expired',
  Expiring: 'mySchedule.todo.expiring',
};

/** The person's to-dos: every requirement that is missing, expired, or expiring. */
export function todosOf(summary: ComplianceSummary): Todo[] {
  const todos: Todo[] = [];
  for (const item of summary.items) {
    const key = TODO_WORDS[item.state];
    if (!key) continue;
    const fix = item.actionKey ? FIXES[item.actionKey] : undefined;
    todos.push({
      item,
      key,
      fixPath: fix?.path ?? null,
      fixKey: fix?.key ?? null,
    });
  }
  return todos;
}

/** True when a to-do stops the person from serving. */
export function blocksServing(summary: ComplianceSummary | null): boolean {
  return (
    summary?.items.some(
      item =>
        item.blocking && (item.state === 'Missing' || item.state === 'Expired')
    ) ?? false
  );
}

/** The calendar link only when it is an https address; anything else is dropped. */
export function safeFeedUrl(url: string | null | undefined): string | null {
  if (!url) return null;
  try {
    const parsed = new URL(url);
    return parsed.protocol === 'https:' ? parsed.href : null;
  } catch {
    return null;
  }
}
