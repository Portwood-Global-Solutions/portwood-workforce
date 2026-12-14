/**
 * The link in a coverage or open-shift email (SWP-006):
 * {{site}}/#/shifts?shift=<shiftId>&on=<YYYY-MM-DD>. It carries only a shift
 * Id and a day, never a key, so it may wait in this tab's storage while the
 * person signs in.
 */
export interface ShiftLink {
  shiftId: string;
  /** The shift's day, YYYY-MM-DD. */
  day: string;
}

/** Where a link waits in this tab while the person signs in. */
export const LINK_KEY = 'pw.signUp.link';

const ID_SHAPE = /^[a-zA-Z0-9]{15}(?:[a-zA-Z0-9]{3})?$/;
const DAY_SHAPE = /^(\d{4})-(\d{2})-(\d{2})$/;

/** Today in the person's time zone, YYYY-MM-DD. */
export function localDay(now: Date = new Date()): string {
  const month = String(now.getMonth() + 1).padStart(2, '0');
  const day = String(now.getDate()).padStart(2, '0');
  return `${now.getFullYear()}-${month}-${day}`;
}

function realDay(value: string): boolean {
  const parts = DAY_SHAPE.exec(value);
  if (!parts) return false;
  const [year, month, day] = [
    Number(parts[1]),
    Number(parts[2]),
    Number(parts[3]),
  ];
  const date = new Date(Date.UTC(year, month - 1, day));
  return (
    date.getUTCFullYear() === year &&
    date.getUTCMonth() === month - 1 &&
    date.getUTCDate() === day
  );
}

/**
 * The link from its two values, or null when either is missing or malformed,
 * or the day has passed: then the page shows as usual.
 */
export function readShiftLink(
  shift: string | null | undefined,
  on: string | null | undefined,
  now: Date = new Date()
): ShiftLink | null {
  const shiftId = (shift ?? '').trim();
  const day = (on ?? '').trim();
  if (!ID_SHAPE.test(shiftId) || !realDay(day)) return null;
  return day < localDay(now) ? null : { shiftId, day };
}

/** The link in an address hash such as "#/shifts?shift=…&on=…", or null. */
export function linkInHash(hash: string, now?: Date): ShiftLink | null {
  const match = /^#\/shifts\?(.*)$/.exec(hash);
  if (!match) return null;
  const values = new URLSearchParams(match[1]);
  return readShiftLink(values.get('shift'), values.get('on'), now);
}

function tabStore(): Storage | null {
  try {
    return globalThis.sessionStorage ?? null;
  } catch {
    return null;
  }
}

/**
 * Keeps the address bar's link in this tab, before the portal sends a
 * signed-out person to Sign in, so the shift opens when they come back.
 */
export function keepLinkFromAddress(): void {
  const link = linkInHash(globalThis.location?.hash ?? '');
  if (link) tabStore()?.setItem(LINK_KEY, `${link.shiftId} ${link.day}`);
}

/** The link waiting in this tab, if it is still good. */
export function storedLink(): ShiftLink | null {
  const [shiftId, day] = (tabStore()?.getItem(LINK_KEY) ?? '').split(' ');
  return readShiftLink(shiftId, day);
}

/** Forgets the waiting link once the page has used it. */
export function forgetStoredLink(): void {
  tabStore()?.removeItem(LINK_KEY);
}
