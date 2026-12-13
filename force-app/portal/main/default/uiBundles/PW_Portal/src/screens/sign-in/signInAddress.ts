import type { Translator } from '@/i18n';

/** The route of the Sign in page, in the URL hash: {{site}}/#/sign-in. */
export const SIGN_IN_PATH = '/sign-in';

/**
 * The sign-in email links to {{site}}/sign-in#link=<key> (PW_MagicLinkService.signInUrl).
 * The key sits after # so it never reaches a server log. The contract allows 64 characters.
 */
const LINK_IN_HASH = /^#link=([A-Za-z0-9_-]{1,64})$/;

/** The parts of window the link reader touches, so tests can pass their own. */
export interface AddressBar {
  location: Pick<Location, 'hash' | 'pathname' | 'search'>;
  history: Pick<History, 'replaceState'>;
}

/**
 * Reads the link key from the address and takes it out at once, before the hash
 * router reads the address. Replacing the history entry means Back cannot bring
 * the key back. The page lands on #/sign-in, at the site's own path.
 * @returns the key, or null when the address holds none
 */
export function takeLinkKey(bar: AddressBar = window): string | null {
  const match = LINK_IN_HASH.exec(bar.location.hash);
  if (!match?.[1]) return null;
  const path = bar.location.pathname.endsWith(SIGN_IN_PATH)
    ? bar.location.pathname.slice(0, -SIGN_IN_PATH.length) || '/'
    : bar.location.pathname;
  bar.history.replaceState(
    null,
    '',
    `${path}${bar.location.search}#${SIGN_IN_PATH}`
  );
  return match[1];
}

const BROWSERS: [RegExp, string][] = [
  [/Edg\//, 'Edge'],
  [/OPR\/|Opera/, 'Opera'],
  [/Firefox\//, 'Firefox'],
  [/Chrome\//, 'Chrome'],
  [/Safari\//, 'Safari'],
];

const SYSTEMS: [RegExp, string][] = [
  [/iPhone|iPad|iPod/, 'iOS'],
  [/Android/, 'Android'],
  [/Windows/, 'Windows'],
  [/Mac OS X|Macintosh/, 'Mac'],
  [/CrOS/, 'ChromeOS'],
  [/Linux/, 'Linux'],
];

function firstMatch(list: [RegExp, string][], text: string): string | null {
  return list.find(([pattern]) => pattern.test(text))?.[1] ?? null;
}

/** A name for this device in the volunteer's list of devices, such as "Chrome on Windows". */
export function describeDevice(userAgent: string, t: Translator['t']): string {
  const browser = firstMatch(BROWSERS, userAgent);
  const system = firstMatch(SYSTEMS, userAgent);
  const label =
    browser && system
      ? t('signIn.device.named', { browser, system })
      : t('signIn.device.unknown');
  return label.slice(0, 80);
}
