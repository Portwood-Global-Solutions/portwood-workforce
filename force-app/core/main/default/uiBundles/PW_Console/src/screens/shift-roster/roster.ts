import {
  PwApiError,
  type AssignmentResult,
  type AssignmentStatus,
  type AssignmentView,
  type EligibilityReason,
  type EligibilityReasonCode,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';

/** Rows on one page of the roster. */
export const ROSTER_PAGE_SIZE = 50;

/** The longest cancel reason the service takes. */
export const REASON_MAX = 255;

/** Statuses a person can be rated in: they worked the shift. */
export const RATEABLE: readonly AssignmentStatus[] = [
  'Checked In',
  'Completed',
];

/** Statuses that can still be cancelled. */
export const CANCELLABLE: readonly AssignmentStatus[] = [
  'Requested',
  'Confirmed',
  'Waitlisted',
  'Checked In',
];

export const STATUS_WORDS: Record<AssignmentStatus, MessageKey> = {
  Requested: 'shiftRoster.status.requested',
  Confirmed: 'shiftRoster.status.confirmed',
  Waitlisted: 'shiftRoster.status.waitlisted',
  Cancelled: 'shiftRoster.status.cancelled',
  'Checked In': 'shiftRoster.status.checkedIn',
  Completed: 'shiftRoster.status.completed',
  'No Show': 'shiftRoster.status.noShow',
};

export const STATUS_TONES: Record<AssignmentStatus, StatusTone> = {
  Requested: 'info',
  Confirmed: 'success',
  Waitlisted: 'warning',
  Cancelled: 'danger',
  'Checked In': 'success',
  Completed: 'info',
  'No Show': 'danger',
};

const REASON_WORDS: Record<EligibilityReasonCode, MessageKey> = {
  CapacityFull: 'shiftRoster.reason.capacityFull',
  Overlap: 'shiftRoster.reason.overlap',
  MissingWaiver: 'shiftRoster.reason.missingWaiver',
  ExpiredWaiver: 'shiftRoster.reason.expiredWaiver',
  MissingTraining: 'shiftRoster.reason.missingTraining',
  ExpiredCredential: 'shiftRoster.reason.expiredCredential',
  BelowMinimumAge: 'shiftRoster.reason.belowMinimumAge',
  GuardianRequired: 'shiftRoster.reason.guardianRequired',
  MissingSkill: 'shiftRoster.reason.missingSkill',
  ScreeningIncomplete: 'shiftRoster.reason.screeningIncomplete',
  BackgroundCheckNotClear: 'shiftRoster.reason.backgroundCheckNotClear',
  DoNotPlace: 'shiftRoster.reason.doNotPlace',
  ShiftClosed: 'shiftRoster.reason.shiftClosed',
  CustomRule: 'shiftRoster.reason.customRule',
};

/** The catalog key for a failed call: the label the service sent, else "something went wrong". */
export function errorKey(error: unknown): MessageKey {
  return (
    (error instanceof PwApiError && keyByCustomLabel[error.labelKey]) ||
    'shared.error.unexpected'
  );
}

/** Words for one reason someone cannot come: the service's own label when the catalog has it. */
export function reasonKey(reason: EligibilityReason): MessageKey {
  return (
    keyByCustomLabel[reason.messageKey] ??
    REASON_WORDS[reason.code] ??
    'shiftRoster.reason.customRule'
  );
}

/** The roster sorted by name, so pages never move around. */
export function sortRoster(rows: AssignmentView[]): AssignmentView[] {
  return [...rows].sort(
    (a, b) =>
      a.contactName.localeCompare(b.contactName) ||
      a.assignmentId.localeCompare(b.assignmentId)
  );
}

/** Counts how many people were added, put in line, and left out. */
export function tally(results: AssignmentResult[]) {
  let placed = 0;
  let waiting = 0;
  for (const result of results) {
    if (!result.assignmentId) continue;
    if (result.status === 'Waitlisted') waiting += 1;
    else placed += 1;
  }
  return { placed, waiting, missed: results.length - placed - waiting };
}

/** The time part of an ISO date-time as HH:MM on this computer's clock. */
export function clock(value: string): string {
  const at = new Date(value);
  const two = (n: number) => String(n).padStart(2, '0');
  return `${two(at.getHours())}:${two(at.getMinutes())}`;
}
