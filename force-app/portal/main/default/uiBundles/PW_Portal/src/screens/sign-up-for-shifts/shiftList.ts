import type {
  EligibilityReason,
  EligibilityReasonCode,
  OpenShiftView,
} from '@/api/generated';
import { PwApiError } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { labeledErrorKey } from '@/wizard';

/** Shifts shown on one page of the list (docs/design/standard.md, section 7). */
export const PAGE_SIZE = 25;

export type SortOrder = 'soonest' | 'latest';

/** The label key a session failure answers with: the person must sign in again. */
export const SIGNED_OUT = 'PW_Error_Not_Authorized';

/** The shifts sorted by start time, soonest or latest first. */
export function sortShifts(
  shifts: readonly OpenShiftView[],
  order: SortOrder
): OpenShiftView[] {
  const sign = order === 'soonest' ? 1 : -1;
  return [...shifts].sort(
    (a, b) => sign * (Date.parse(a.startsAt) - Date.parse(b.startsAt))
  );
}

/** How many pages the list takes (at least one). */
export function pageCount(total: number, size = PAGE_SIZE): number {
  return Math.max(1, Math.ceil(total / size));
}

/** The rows on one page, counting pages from 1. */
export function pageOf<Row>(
  rows: readonly Row[],
  page: number,
  size = PAGE_SIZE
): Row[] {
  return rows.slice((page - 1) * size, page * size);
}

/** The day of a shift in the short form tables use, such as "Sat, Mar 6". */
export function shiftDay(startsAt: string, locale: string): string {
  return new Intl.DateTimeFormat(locale, {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  }).format(new Date(startsAt));
}

/** The hours of a shift, such as "9:00 AM – 12:00 PM", in the person's time zone. */
export function shiftHours(
  startsAt: string,
  endsAt: string,
  locale: string
): string {
  return new Intl.DateTimeFormat(locale, {
    hour: 'numeric',
    minute: '2-digit',
  }).formatRange(new Date(startsAt), new Date(endsAt));
}

/** "Sat, Mar 6, 9:00 AM – 12:00 PM" in the person's language and time zone. */
export function formatShiftTime(
  startsAt: string,
  endsAt: string,
  locale: string
): string {
  return `${shiftDay(startsAt, locale)}, ${shiftHours(startsAt, endsAt, locale)}`;
}

/**
 * True when the shift has no spot left: the list said none are left, or the
 * eligibility check says it is full (CapacityFull, which never blocks, because
 * the person can still join the waitlist). An Open-Ended shift (spotsLeft
 * blank) is never full.
 */
export function isFull(
  shift: OpenShiftView,
  reasons: readonly EligibilityReason[]
): boolean {
  const none = shift.spotsLeft != null && shift.spotsLeft <= 0;
  return none || reasons.some(reason => reason.code === 'CapacityFull');
}

/** The catalog key for an error any operation threw. */
export function errorKey(error: unknown): MessageKey {
  return (
    (error instanceof PwApiError ? labeledErrorKey(error) : null) ??
    'shared.error.unexpected'
  );
}

/** True when the error means the portal session is gone. */
export function isSignedOut(error: unknown): boolean {
  return error instanceof PwApiError && error.labelKey === SIGNED_OUT;
}

const REASON_KEYS: Record<EligibilityReasonCode, MessageKey> = {
  CapacityFull: 'signUp.reason.capacityFull',
  Overlap: 'signUp.reason.overlap',
  MissingWaiver: 'signUp.reason.missingWaiver',
  ExpiredWaiver: 'signUp.reason.expiredWaiver',
  MissingTraining: 'signUp.reason.missingTraining',
  ExpiredCredential: 'signUp.reason.expiredCredential',
  BelowMinimumAge: 'signUp.reason.belowMinimumAge',
  GuardianRequired: 'signUp.reason.guardianRequired',
  MissingSkill: 'signUp.reason.missingSkill',
  ScreeningIncomplete: 'signUp.reason.screeningIncomplete',
  BackgroundCheckNotClear: 'signUp.reason.backgroundCheckNotClear',
  DoNotPlace: 'signUp.reason.doNotPlace',
  ShiftClosed: 'signUp.reason.shiftClosed',
  CustomRule: 'signUp.reason.customRule',
};

/**
 * The words for one reason: the service's own label when the catalog has it, otherwise the
 * page's plain words for the reason code.
 */
export function reasonKey(reason: EligibilityReason): MessageKey {
  return keyByCustomLabel[reason.messageKey] ?? REASON_KEYS[reason.code];
}

/** The words for the link that fixes a reason. */
export function reasonActionKey(reason: EligibilityReason): MessageKey {
  if (reason.actionKey) {
    const key = keyByCustomLabel[reason.actionKey];
    if (key) return key;
  }
  return reason.code === 'MissingWaiver' || reason.code === 'ExpiredWaiver'
    ? 'signUp.reasonAction.waiver'
    : 'signUp.reasonAction.other';
}

/**
 * A link the page may show for a reason: only a portal route (#/...) or a path on this site.
 * Anything else (another host, javascript:, a protocol-relative URL) is dropped.
 */
export function safeActionUrl(url: string | null | undefined): string | null {
  if (!url || url.length > 2000 || /[\s\\]/.test(url)) return null;
  if (url.startsWith('#/')) return url;
  if (url.startsWith('/') && !url.startsWith('//')) return url;
  return null;
}
