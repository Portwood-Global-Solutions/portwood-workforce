import { PwApiError, type WaitlistEntry } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';

/** Rows on one page of the waitlist. */
export const WAITLIST_PAGE_SIZE = 50;

/** The catalog key for a failed call: the label the service sent, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  return (
    (error instanceof PwApiError && keyByCustomLabel[error.labelKey]) ||
    'shared.error.unexpected'
  );
}

/** The line in order: by place, then by when they asked, so ties never jump around. */
export function sortLine(rows: WaitlistEntry[]): WaitlistEntry[] {
  return [...rows].sort(
    (a, b) =>
      a.position - b.position ||
      a.requestedAt.localeCompare(b.requestedAt) ||
      a.assignmentId.localeCompare(b.assignmentId)
  );
}

/**
 * The whole line's Assignment Ids after moving one person by `step` places
 * (-1 is up). Null when the move would leave the line.
 */
export function moved(
  rows: WaitlistEntry[],
  assignmentId: string,
  step: number
): string[] | null {
  const ids = rows.map(row => row.assignmentId);
  const from = ids.indexOf(assignmentId);
  const to = from + step;
  if (from < 0 || to < 0 || to >= ids.length) return null;
  ids.splice(from, 1);
  ids.splice(to, 0, assignmentId);
  return ids;
}
