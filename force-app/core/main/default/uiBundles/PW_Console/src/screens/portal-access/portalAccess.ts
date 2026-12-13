// Portal access (IDN-003): the rules behind the screen, apart from React so
// they are easy to test.
import { PwApiError, type RecordResult } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';

export const PORTAL_ACCESS_ROUTE = '/portal-access';
export const PORTAL_ACCESS_HELP = 'manage-portal-sign-ins';
export const MAX_PEOPLE = 200;
export const RESULTS_PAGE_SIZE = 25;

// A Contact Id: the 003 key prefix, then 12 or 15 more letters and digits.
const CONTACT_ID = /^003[A-Za-z0-9]{12}(?:[A-Za-z0-9]{3})?$/;

export type PeopleCheck =
  | { ok: true; contactIds: string[] }
  | { ok: false; key: MessageKey; value?: string };

/** The Contact Ids typed one a line (commas and spaces work too), with repeats left out. */
export function readContactIds(text: string): PeopleCheck {
  const seen = new Set<string>();
  const contactIds: string[] = [];
  for (const part of text.split(/[\s,;]+/)) {
    const value = part.trim();
    if (!value) continue;
    if (!CONTACT_ID.test(value)) {
      return { ok: false, key: 'portalAccess.people.badId', value };
    }
    if (!seen.has(value)) {
      seen.add(value);
      contactIds.push(value);
    }
  }
  if (contactIds.length === 0) {
    return { ok: false, key: 'portalAccess.people.blank' };
  }
  if (contactIds.length > MAX_PEOPLE) {
    return { ok: false, key: 'portalAccess.people.tooMany' };
  }
  return { ok: true, contactIds };
}

/** The catalog key for an error key or a failed call, so it shows in plain words. */
export function messageKeyFor(error: unknown): MessageKey {
  const labelKey =
    error instanceof PwApiError
      ? error.labelKey
      : typeof error === 'string'
        ? error
        : '';
  return keyByCustomLabel[labelKey] ?? 'common.error.generic';
}

/** The label key of a failed call, or none. */
export function labelKeyOf(error: unknown): string | undefined {
  return error instanceof PwApiError ? error.labelKey : undefined;
}

/** Results to fix first, then by Contact Id, so a long list reads the same each time. */
export function sortResults(results: RecordResult[]): RecordResult[] {
  return [...results].sort(
    (a, b) =>
      Number(a.success) - Number(b.success) ||
      (a.recordId ?? '').localeCompare(b.recordId ?? '')
  );
}
