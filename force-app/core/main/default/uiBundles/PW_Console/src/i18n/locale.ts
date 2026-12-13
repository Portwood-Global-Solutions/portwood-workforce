import type { Locale } from './translator';

interface HostEnv {
  SFDC_ENV?: { locale?: string; language?: string };
  navigator?: { languages?: readonly string[]; language?: string };
}

/** Maps a BCP 47 tag such as `es-MX` to a supported locale. */
export function toLocale(tag: string | undefined | null): Locale | null {
  if (!tag) return null;
  const base = tag.toLowerCase().split(/[-_]/)[0];
  if (base === 'es') return 'es';
  if (base === 'en') return 'en';
  return null;
}

/**
 * The user's language: what Salesforce passes to the bundle, then the
 * browser's languages in order, then English. (The page's own lang
 * attribute is not a signal: index.html ships with lang="en".)
 */
export function detectLocale(env: HostEnv = globalThis as HostEnv): Locale {
  const candidates = [
    env.SFDC_ENV?.language,
    env.SFDC_ENV?.locale,
    ...(env.navigator?.languages ?? []),
    env.navigator?.language,
  ];
  for (const candidate of candidates) {
    const locale = toLocale(candidate);
    if (locale) return locale;
  }
  return 'en';
}
