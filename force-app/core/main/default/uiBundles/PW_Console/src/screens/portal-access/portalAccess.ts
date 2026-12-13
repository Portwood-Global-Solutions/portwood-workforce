// Portal access (IDN-003, IDN-010): the rules behind the screen, apart from
// React so they are easy to test.
import {
  PwApiError,
  type PersonSummary,
  type RecordResult,
} from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import type { MessageKey } from '@/i18n';

export const PORTAL_ACCESS_ROUTE = '/portal-access';
export const PORTAL_ACCESS_HELP = 'manage-portal-sign-ins';
export const MAX_PEOPLE = 200;
export const RESULTS_PAGE_SIZE = 25;
/** People.listPeople needs at least 2 letters. */
export const MIN_SEARCH_LETTERS = 2;
export const SEARCH_PAGE_SIZE = 25;
/** How long typing must pause before the search runs. */
export const SEARCH_WAIT_MS = 300;

/** A person picked for End sessions or Create portal users. */
export interface PickedPerson {
  contactId: string;
  /** Blank for a person a record page sent, until the search finds them. */
  name?: string;
}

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

/** The people a record page sent (?contact=<id>), checked like typed Ids. */
export function peopleFromLink(contactIds: string[]): PickedPerson[] {
  const check = readContactIds(contactIds.join('\n'));
  return check.ok ? check.contactIds.map(contactId => ({ contactId })) : [];
}

/** Email, chapter, and Volunteer Status, the ones the person has. */
export function describePerson(person: PersonSummary): string {
  return [person.email, person.chapterName, person.volunteerStatus]
    .filter(Boolean)
    .join(', ');
}

/** The people picked so far plus everyone on the page, each once. */
export function pickAll(
  picked: PickedPerson[],
  found: PersonSummary[]
): PickedPerson[] {
  const known = new Set(picked.map(person => person.contactId));
  const added = found
    .filter(person => !known.has(person.contactId))
    .map(person => ({ contactId: person.contactId, name: person.name }));
  return [...picked, ...added];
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

/**
 * Results to fix first, then by name (or Contact Id when the name is not
 * known), so a long list reads the same each time.
 */
export function sortResults(
  results: RecordResult[],
  names: ReadonlyMap<string, string> = new Map()
): RecordResult[] {
  const nameOf = (result: RecordResult) =>
    names.get(result.recordId ?? '') ?? result.recordId ?? '';
  return [...results].sort(
    (a, b) =>
      Number(a.success) - Number(b.success) ||
      nameOf(a).localeCompare(nameOf(b))
  );
}
