import {
  PwApiError,
  type PlacementStatus,
  type PlacementView,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { StatusTone } from '@/ui';

/** Roles per page: easy to scroll on a phone. */
export const PAGE_SIZE = 25;
/** PlacementHoursInput.description holds at most 1,000 characters. */
export const WHAT_MAX = 1000;

/** The catalog key for a failed call: the error's label, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    const key = keyByCustomLabel[error.labelKey];
    if (key) return key;
  }
  return 'shared.error.unexpected';
}

const STATUS: Record<
  PlacementStatus,
  { key: MessageKey; tone: StatusTone; open: boolean }
> = {
  Active: { key: 'myCommitments.status.active', tone: 'success', open: true },
  Paused: { key: 'myCommitments.status.paused', tone: 'warning', open: true },
  Proposed: {
    key: 'myCommitments.status.proposed',
    tone: 'info',
    open: true,
  },
  Completed: {
    key: 'myCommitments.status.completed',
    tone: 'success',
    open: false,
  },
  Ended: { key: 'myCommitments.status.ended', tone: 'info', open: false },
};

export function commitmentStatus(status: PlacementStatus) {
  return STATUS[status] ?? STATUS.Ended;
}

/** Open roles (which take hours) first, then by role name, then by start. */
export function sortCommitments(rows: PlacementView[]): PlacementView[] {
  return [...rows].sort(
    (a, b) =>
      Number(commitmentStatus(b.status).open) -
        Number(commitmentStatus(a.status).open) ||
      a.roleName.localeCompare(b.roleName, undefined, {
        sensitivity: 'base',
      }) ||
      a.startDate.localeCompare(b.startDate)
  );
}

export interface HoursForm {
  entryDate: string;
  hours: string;
  description: string;
}

export type HoursProblems = Partial<Record<keyof HoursForm, MessageKey>>;

/** What to fix before the hours can be sent; empty when they can. */
export function checkHours(form: HoursForm, today: string): HoursProblems {
  const problems: HoursProblems = {};
  if (!form.entryDate) problems.entryDate = 'myCommitments.form.needDate';
  else if (form.entryDate > today)
    problems.entryDate = 'myCommitments.form.future';
  const hours = Number(form.hours);
  if (!form.hours || !Number.isFinite(hours) || hours <= 0)
    problems.hours = 'myCommitments.form.needHours';
  if (!form.description.trim())
    problems.description = 'myCommitments.form.needWhat';
  return problems;
}
