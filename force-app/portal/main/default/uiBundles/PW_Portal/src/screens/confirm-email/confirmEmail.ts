// Confirm email (IDN-008): the rules behind the page an email change link
// opens, apart from React so they are easy to test.
import type { OutputOf } from '@/api/generated';

export type EmailChangeAck = OutputOf<'PortalIdentity.confirmEmailChange'>;

/** The hash route, and the path in the emailed link ({site}/confirm-email#link=<key>). */
export const CONFIRM_EMAIL_PATH = 'confirm-email';
export const EMAIL_CHANGED = 'myProfile.email.changed';
export const RATE_LIMITED = 'PW_Error_Rate_Limited';

interface AddressBar {
  location: Pick<Location, 'hash' | 'pathname' | 'search'>;
  history: Pick<History, 'replaceState'>;
}

let pendingKey: string | null = null;
let confirmation: Promise<EmailChangeAck> | null = null;

/**
 * Takes the key from an email change link and removes it from the address
 * bar at once, so it never stays in the address bar or history, and sends the
 * page to Confirm email. Only a link to the confirm-email path counts, so a
 * sign-in link is left for Sign in. route.tsx calls it as the portal loads,
 * before the hash router starts and before Sign in looks for its own link.
 */
export function takeConfirmKey(
  bar: AddressBar = window as unknown as AddressBar
): void {
  if (
    !bar.location.pathname
      .replace(/\/+$/, '')
      .endsWith(`/${CONFIRM_EMAIL_PATH}`)
  ) {
    return;
  }
  const key = new URLSearchParams(bar.location.hash.replace(/^#/, '')).get(
    'link'
  );
  if (key === null) return;
  bar.history.replaceState(
    null,
    '',
    `${bar.location.pathname}${bar.location.search}#/${CONFIRM_EMAIL_PATH}`
  );
  pendingKey = key || null;
  confirmation = null;
}

/**
 * Sends the link's key once, however often the page mounts, and forgets the
 * key: it works only once. Later calls get the same answer. Null when the
 * page was opened without a key.
 */
export function confirmOnce(
  confirm: (linkKey: string) => Promise<EmailChangeAck>
): Promise<EmailChangeAck> | null {
  if (!confirmation && pendingKey) {
    confirmation = confirm(pendingKey);
    pendingKey = null;
  }
  return confirmation;
}

/** Forgets the key and the answer, as a fresh page load would. */
export function clearConfirmation(): void {
  pendingKey = null;
  confirmation = null;
}
