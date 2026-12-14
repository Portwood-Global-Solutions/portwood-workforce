import { PwApiError, type SwapOffer } from '@/api/generated';
import type { MessageKey } from '@/i18n';
import { keyByCustomLabel } from '@/i18n/generated/catalog';

/** Shifts per page: a phone screen or two. */
export const PAGE_SIZE = 10;

/** Where the booking from the link waits while the person signs in: this tab only, never a log or a URL. */
export const OFFER_KEY = 'pw.swap.offer';

export const SIGNED_OUT = 'PW_Error_Not_Authorized';

/** Salesforce record Ids are 15 or 18 letters and digits. */
const ID_SHAPE = /^[A-Za-z0-9]{15}(?:[A-Za-z0-9]{3})?$/;

export const SORT_KEYS = ['soonest', 'latest'] as const;
export type SortKey = (typeof SORT_KEYS)[number];

/** A booking Id from a link, or null when it cannot be one. */
export function cleanId(value: string | null | undefined): string | null {
  const id = (value ?? '').trim();
  return ID_SHAPE.test(id) ? id : null;
}

/** A sorted copy; ties fall back to the swap Id so the order never jumps. */
export function sortOffers(offers: SwapOffer[], sort: SortKey): SwapOffer[] {
  const direction = sort === 'soonest' ? 1 : -1;
  return [...offers].sort(
    (a, b) =>
      direction * a.startsAt.localeCompare(b.startsAt) ||
      a.swapId.localeCompare(b.swapId)
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The offers on one page, counting pages from 1. */
export function pageOf<T>(items: T[], page: number): T[] {
  return items.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
}

/** The label key a failed call answered with. */
export function labelOf(error: unknown): string {
  return error instanceof PwApiError ? error.labelKey : 'PW_Error_Unexpected';
}

/** The plain words for a label key. */
export function messageFor(labelKey: string): MessageKey {
  return keyByCustomLabel[labelKey] ?? 'shared.error.unexpected';
}

/** "HH:MM" in the person's own time, from an ISO date and time. */
export function localTime(iso: string): string {
  const at = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(at.getHours())}:${pad(at.getMinutes())}`;
}

/** sessionStorage, when the browser allows it. */
export function tabStore(): Storage | null {
  try {
    return globalThis.sessionStorage ?? null;
  } catch {
    return null;
  }
}
