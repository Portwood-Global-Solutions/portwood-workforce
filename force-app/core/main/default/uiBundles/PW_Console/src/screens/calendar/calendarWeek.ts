import { PwApiError, type ShiftStatus, type ShiftView } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { toIsoDate, type MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

/** Rows on one page of the Calendar. */
export const CALENDAR_PAGE_SIZE = 50;

/** The Monday that starts the week holding this day, at midnight on this computer's clock. */
export function weekStart(day: Date): Date {
  const start = new Date(day.getFullYear(), day.getMonth(), day.getDate());
  start.setDate(start.getDate() - ((start.getDay() + 6) % 7));
  return start;
}

/** The day this many days later. */
export function addDays(day: Date, days: number): Date {
  const next = new Date(day);
  next.setDate(next.getDate() + days);
  return next;
}

/** The week from Monday to Sunday, as the CalendarQuery range wants it. */
export function weekRange(start: Date): { startDate: string; endDate: string } {
  return { startDate: toIsoDate(start), endDate: toIsoDate(addDays(start, 6)) };
}

/** A date-time as HH:MM on this computer's clock. */
export function clock(value: string): string {
  const at = new Date(value);
  const two = (n: number) => String(n).padStart(2, '0');
  return `${two(at.getHours())}:${two(at.getMinutes())}`;
}

/** A day (YYYY-MM-DD) and a time (HH:MM) on this computer's clock, as an ISO date-time. */
export function toDateTime(day: string, time: string): string {
  const [y, m, d] = day.split('-').map(Number);
  const [h, min] = time.split(':').map(Number);
  return new Date(y ?? 0, (m ?? 1) - 1, d ?? 1, h ?? 0, min ?? 0).toISOString();
}

/** Minutes from one HH:MM to another on the same day. */
export function minutesBetween(from: string, to: string): number {
  const toMinutes = (value: string) => {
    const [h, m] = value.split(':').map(Number);
    return (h ?? 0) * 60 + (m ?? 0);
  };
  return toMinutes(to) - toMinutes(from);
}

/** A whole number of 1 or more, or null. */
export function wholeNumber(value: string): number | null {
  return /^\d+$/.test(value.trim()) && Number(value) >= 1
    ? Number(value)
    : null;
}

/** Shifts by start time, then role, so the order never depends on the service. */
export function sortShifts(shifts: ShiftView[]): ShiftView[] {
  return [...shifts].sort(
    (a, b) =>
      a.startsAt.localeCompare(b.startsAt) ||
      a.roleName.localeCompare(b.roleName) ||
      a.shiftId.localeCompare(b.shiftId)
  );
}

export const STATUS_WORDS: Record<ShiftStatus, MessageKey> = {
  Open: 'calendar.status.open',
  Full: 'calendar.status.full',
  Cancelled: 'calendar.status.cancelled',
  Completed: 'calendar.status.completed',
};

export const STATUS_TONES: Record<ShiftStatus, StatusTone> = {
  Open: 'success',
  Full: 'warning',
  Cancelled: 'danger',
  Completed: 'info',
};

/** The catalog key for a failed call: the label the service sent, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  return (
    (error instanceof PwApiError && keyByCustomLabel[error.labelKey]) ||
    'shared.error.unexpected'
  );
}
