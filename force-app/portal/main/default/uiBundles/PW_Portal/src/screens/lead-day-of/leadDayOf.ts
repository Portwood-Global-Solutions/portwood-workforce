import {
  PwApiError,
  type AssignmentStatus,
  type AssignmentView,
  type IncidentKind,
  type IncidentSeverity,
  type RosterActionType,
  type YesNoUnsure,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';

/** Roster rows per page: a phone screen or two. */
export const PAGE_SIZE = 25;

/** How far ahead the list of shifts looks. */
export const DAYS_AHEAD = 7;

/** Salesforce record Ids are 15 or 18 letters and digits. */
const ID_SHAPE = /^[A-Za-z0-9]{15}(?:[A-Za-z0-9]{3})?$/;

/** A shift Id from the address, or null when it cannot be one. */
export function cleanId(value: string | null | undefined): string | null {
  const id = (value ?? '').trim();
  return ID_SHAPE.test(id) ? id : null;
}

/** The label key a failed call answered with. */
export function labelOf(error: unknown): string {
  return error instanceof PwApiError ? error.labelKey : 'PW_Error_Unexpected';
}

/** The plain words for a label key. */
export function messageFor(labelKey: string): MessageKey {
  return keyByCustomLabel[labelKey] ?? 'shared.error.unexpected';
}

/** "YYYY-MM-DD" for a day some days after the given one, in the person's own time. */
export function isoDay(from: Date, addDays = 0): string {
  const day = new Date(
    from.getFullYear(),
    from.getMonth(),
    from.getDate() + addDays
  );
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${day.getFullYear()}-${pad(day.getMonth() + 1)}-${pad(day.getDate())}`;
}

export const STATUS_WORDS: Record<AssignmentStatus, MessageKey> = {
  Requested: 'leadDayOf.status.requested',
  Confirmed: 'leadDayOf.status.confirmed',
  Waitlisted: 'leadDayOf.status.waitlisted',
  Cancelled: 'leadDayOf.status.cancelled',
  'Checked In': 'leadDayOf.status.checkedIn',
  Completed: 'leadDayOf.status.completed',
  'No Show': 'leadDayOf.status.noShow',
};

/** The taps a row offers for its status, in order. */
export function actionsFor(status: AssignmentStatus): RosterActionType[] {
  if (status === 'Confirmed' || status === 'Requested')
    return ['CheckIn', 'NoShow'];
  if (status === 'Checked In') return ['CheckOut', 'Undo'];
  if (status === 'No Show' || status === 'Completed') return ['Undo'];
  return [];
}

export const ACTION_WORDS: Record<RosterActionType, MessageKey> = {
  CheckIn: 'leadDayOf.action.checkIn',
  CheckOut: 'leadDayOf.action.checkOut',
  NoShow: 'leadDayOf.action.noShow',
  Undo: 'leadDayOf.action.undo',
};

/** People who are on the shift: not cancelled and not on the wait list. */
export function onShift(rows: AssignmentView[]): AssignmentView[] {
  return rows.filter(
    row => row.status !== 'Cancelled' && row.status !== 'Waitlisted'
  );
}

/** Sorted by name, then Id, so the order never jumps. */
export function byName(rows: AssignmentView[]): AssignmentView[] {
  return [...rows].sort(
    (a, b) =>
      a.contactName.localeCompare(b.contactName) ||
      a.assignmentId.localeCompare(b.assignmentId)
  );
}

/** Who closing out counts as came (here now or done) and as did not come (everyone else on the shift). */
export function closeOutSplit(rows: AssignmentView[]): {
  came: string[];
  missed: string[];
} {
  const came: string[] = [];
  const missed: string[] = [];
  for (const row of onShift(rows)) {
    if (row.status === 'Checked In' || row.status === 'Completed')
      came.push(row.assignmentId);
    else missed.push(row.assignmentId);
  }
  return { came, missed };
}

export const KINDS: [IncidentKind, MessageKey][] = [
  ['Injury', 'leadDayOf.incident.kind.injury'],
  ['Near Miss', 'leadDayOf.incident.kind.nearMiss'],
  ['Property Damage', 'leadDayOf.incident.kind.damage'],
  ['Behavior', 'leadDayOf.incident.kind.behavior'],
  ['Illness', 'leadDayOf.incident.kind.illness'],
  ['Other', 'leadDayOf.incident.kind.other'],
];

export const SEVERITIES: [IncidentSeverity, MessageKey][] = [
  ['Low', 'leadDayOf.incident.severity.low'],
  ['Medium', 'leadDayOf.incident.severity.medium'],
  ['High', 'leadDayOf.incident.severity.high'],
  ['Critical', 'leadDayOf.incident.severity.critical'],
];

export const HURT: [YesNoUnsure, MessageKey][] = [
  ['No', 'leadDayOf.incident.hurt.no'],
  ['Yes', 'leadDayOf.incident.hurt.yes'],
  ['Unsure', 'leadDayOf.incident.hurt.unsure'],
];
