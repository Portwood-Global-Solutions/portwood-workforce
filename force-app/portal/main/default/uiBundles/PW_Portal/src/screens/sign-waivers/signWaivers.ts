// Waivers (WVR-005): the rules behind the page, apart from React so they are
// easy to test.
import type {
  AcceptanceStatus,
  SignedWaiverView,
  WaiverToSign,
} from '@/api/generated';
import type { MessageKey } from '@/i18n';
import type { StatusTone } from '@/ui';
import { labeledErrorKey } from '@/wizard';

export type { SignedWaiverView, WaiverToSign } from '@/api/generated';

export const WAIVERS_PATH = 'waivers';
/** Rows on one page of a waiver table (design standard, section 7). */
export const WAIVER_PAGE_SIZE = 25;
/** The longest typed name the service takes. */
export const TYPED_NAME_MAX = 120;
/** The longest drawn mark the service takes, as base64 text. */
export const INK_MAX = 400000;
/** The service's answer when the waiver changed while it was open. */
export const TEXT_CHANGED = 'PW_Error_Wvr_Text_Changed';

const ENTITIES: Record<string, string> = {
  amp: '&',
  lt: '<',
  gt: '>',
  quot: '"',
  apos: "'",
  nbsp: ' ',
};

function decode(text: string): string {
  return text.replace(
    /&(#x[0-9a-f]+|#\d+|[a-z]+);/gi,
    (whole, name: string) => {
      if (name.startsWith('#')) {
        const code =
          name[1] === 'x' || name[1] === 'X'
            ? parseInt(name.slice(2), 16)
            : parseInt(name.slice(1), 10);
        return Number.isFinite(code) && code > 0 && code <= 0x10ffff
          ? String.fromCodePoint(code)
          : whole;
      }
      return ENTITIES[name.toLowerCase()] ?? whole;
    }
  );
}

/**
 * The waiver's HTML as plain paragraphs. The page never puts the HTML in the
 * page as markup: tags are dropped and only the words show.
 */
export function waiverParagraphs(html: string | null | undefined): string[] {
  const text = (html ?? '')
    .replace(/<(script|style)[^>]*>[\s\S]*?<\/\1\s*>/gi, '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/(p|div|li|h[1-6]|tr|blockquote)\s*>/gi, '\n\n')
    .replace(/<[^>]*>/g, '');
  return decode(text)
    .split(/\n[ \t]*\n/)
    .map(block => block.replace(/[ \t]+/g, ' ').trim())
    .filter(Boolean);
}

/** Waivers to sign by waiver name, then by person. */
export function sortToSign(
  waivers: readonly WaiverToSign[],
  locale: string
): WaiverToSign[] {
  return [...waivers].sort(
    (a, b) =>
      a.name.localeCompare(b.name, locale) ||
      a.forContactName.localeCompare(b.forContactName, locale)
  );
}

/** Signed waivers, newest first. */
export function sortSigned(
  waivers: readonly SignedWaiverView[]
): SignedWaiverView[] {
  return [...waivers].sort(
    (a, b) => Date.parse(b.signedOn) - Date.parse(a.signedOn)
  );
}

/** How many pages the list takes (at least one). */
export function pageCount(total: number, size = WAIVER_PAGE_SIZE): number {
  return Math.max(1, Math.ceil(total / size));
}

/** The rows on one page, counting pages from 1. */
export function pageOf<Row>(
  rows: readonly Row[],
  page: number,
  size = WAIVER_PAGE_SIZE
): Row[] {
  return rows.slice((page - 1) * size, page * size);
}

/** A stable key for one waiver and one person. */
export function waiverKey(waiver: WaiverToSign): string {
  return `${waiver.templateId}-${waiver.forContactId}`;
}

/**
 * The same waiver for the same person in a fresh list, after a new version
 * went live: same person and name, any version.
 */
export function sameWaiver(
  list: readonly WaiverToSign[],
  open: WaiverToSign
): WaiverToSign | undefined {
  return (
    list.find(
      w =>
        w.templateId === open.templateId && w.forContactId === open.forContactId
    ) ??
    list.find(w => w.forContactId === open.forContactId && w.name === open.name)
  );
}

/**
 * A link the page may show for a signed copy: only a path on this site, or an
 * address on this site's own origin. Anything else (another host,
 * javascript:, a protocol-relative URL) is dropped.
 */
export function safeDownloadUrl(
  url: string | null | undefined,
  origin: string = globalThis.location?.origin ?? ''
): string | null {
  if (!url || url.length > 2000 || /[\s\\]/.test(url)) return null;
  if (url.startsWith('/') && !url.startsWith('//')) return url;
  if (!origin) return null;
  try {
    const parsed = new URL(url);
    return parsed.origin === origin && parsed.protocol === 'https:'
      ? url
      : null;
  } catch {
    return null;
  }
}

/** The drawn mark, or blank when it is missing or too big to send. */
export function inkToSend(dataUrl: string | null | undefined): string {
  if (!dataUrl?.startsWith('data:image/png;base64,')) return '';
  const base64 = dataUrl.slice('data:image/png;base64,'.length);
  return base64.length <= INK_MAX ? base64 : '';
}

const STATUS: Record<AcceptanceStatus, { key: MessageKey; tone: StatusTone }> =
  {
    Valid: { key: 'signWaivers.status.valid', tone: 'success' },
    Pending: { key: 'signWaivers.status.pending', tone: 'info' },
    Expired: { key: 'signWaivers.status.expired', tone: 'warning' },
    Revoked: { key: 'signWaivers.status.revoked', tone: 'danger' },
  };

/** The badge words and tone for a signed waiver's status. */
export function statusBadge(status: AcceptanceStatus): {
  key: MessageKey;
  tone: StatusTone;
} {
  return STATUS[status] ?? STATUS.Pending;
}

/** The label key of a failed call, or none. */
export function labelKeyOf(error: unknown): string | undefined {
  return typeof error === 'object' && error !== null && 'labelKey' in error
    ? String((error as { labelKey: unknown }).labelKey)
    : undefined;
}

/**
 * The catalog key for a failed call: the service's own words, or the page's
 * own "we couldn't" words when the page cannot name the problem.
 */
export function messageKeyFor(
  error: unknown,
  fallback: MessageKey
): MessageKey {
  return labeledErrorKey(error) ?? fallback;
}
