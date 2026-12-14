import {
  PwApiError,
  type AssignmentStatus,
  type AssignmentView,
  type DateRange,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { toIsoDate, type MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

/** Rows on one page of the schedule. */
export const SCHEDULE_PAGE_SIZE = 50;

export type ScheduleView = 'upcoming' | 'past';

export const STATUS_WORDS: Record<AssignmentStatus, MessageKey> = {
  Requested: 'personSchedule.status.requested',
  Confirmed: 'personSchedule.status.confirmed',
  Waitlisted: 'personSchedule.status.waitlisted',
  Cancelled: 'personSchedule.status.cancelled',
  'Checked In': 'personSchedule.status.checkedIn',
  Completed: 'personSchedule.status.completed',
  'No Show': 'personSchedule.status.noShow',
};

export const STATUS_TONES: Record<AssignmentStatus, StatusTone> = {
  Requested: 'info',
  Confirmed: 'success',
  Waitlisted: 'warning',
  Cancelled: 'danger',
  'Checked In': 'success',
  Completed: 'success',
  'No Show': 'danger',
};

function shift(day: Date, days: number): Date {
  const next = new Date(day.getFullYear(), day.getMonth(), day.getDate());
  next.setDate(next.getDate() + days);
  return next;
}

/** Upcoming is today and the next year; Past is the year before today. */
export function rangeFor(view: ScheduleView, today: Date): DateRange {
  return view === 'upcoming'
    ? { startDate: toIsoDate(today), endDate: toIsoDate(shift(today, 365)) }
    : {
        startDate: toIsoDate(shift(today, -365)),
        endDate: toIsoDate(shift(today, -1)),
      };
}

/** Upcoming soonest first; Past most recent first. */
export function sortSchedule(
  rows: AssignmentView[],
  view: ScheduleView
): AssignmentView[] {
  const sign = view === 'upcoming' ? 1 : -1;
  return [...rows].sort(
    (a, b) =>
      sign * a.startsAt.localeCompare(b.startsAt) ||
      a.assignmentId.localeCompare(b.assignmentId)
  );
}

/** The catalog key for a failed call: the label the service sent, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  return (
    (error instanceof PwApiError && keyByCustomLabel[error.labelKey]) ||
    'shared.error.unexpected'
  );
}

/** The time part of an ISO date-time as HH:MM on this computer's clock. */
export function clock(value: string): string {
  const at = new Date(value);
  const two = (n: number): string => String(n).padStart(2, '0');
  return `${two(at.getHours())}:${two(at.getMinutes())}`;
}
