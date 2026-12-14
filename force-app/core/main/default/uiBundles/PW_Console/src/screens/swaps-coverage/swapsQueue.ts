import type { RecordResult, SwapOffer } from '@/api/generated';

/** Swaps per page: short enough to scan, long enough to clear a weekend at once. */
export const PAGE_SIZE = 25;

export const SORT_KEYS = ['soonest', 'latest', 'offeredBy'] as const;
export type SortKey = (typeof SORT_KEYS)[number];

const byStart = (a: SwapOffer, b: SwapOffer) =>
  a.startsAt.localeCompare(b.startsAt);

const COMPARE: Record<SortKey, (a: SwapOffer, b: SwapOffer) => number> = {
  soonest: byStart,
  latest: (a, b) => byStart(b, a),
  offeredBy: (a, b) =>
    a.offeredByName.localeCompare(b.offeredByName) || byStart(a, b),
};

/** A sorted copy; ties fall back to the swap Id so the order never jumps. */
export function sortSwaps(swaps: SwapOffer[], sort: SortKey): SwapOffer[] {
  return [...swaps].sort(
    (a, b) => COMPARE[sort](a, b) || a.swapId.localeCompare(b.swapId)
  );
}

export function pageCount(total: number): number {
  return Math.max(1, Math.ceil(total / PAGE_SIZE));
}

/** The swaps on one page, counting pages from 1. */
export function pageOf<T>(items: T[], page: number): T[] {
  return items.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
}

export interface DecisionSummary {
  succeeded: string[];
  /** The label key (PW_Error_*) of each swap that failed, by swap Id. */
  failed: Map<string, string | null>;
}

/** What a decision did, swap by swap. */
export function summarize(results: RecordResult[]): DecisionSummary {
  const succeeded: string[] = [];
  const failed = new Map<string, string | null>();
  for (const result of results) {
    if (!result.recordId) continue;
    if (result.success) succeeded.push(result.recordId);
    else failed.set(result.recordId, result.errorKey ?? null);
  }
  return { succeeded, failed };
}

/** The local "HH:mm" of an ISO date-time, for the time formatter. */
export function localTime(iso: string): string {
  const date = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(date.getHours())}:${pad(date.getMinutes())}`;
}
