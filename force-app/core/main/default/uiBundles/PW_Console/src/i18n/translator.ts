import { en, es, type MessageKey } from './generated/catalog';

export type { MessageKey } from './generated/catalog';

export type Locale = 'en' | 'es';
export const LOCALES: readonly Locale[] = ['en', 'es'];

export type MessageParams = Record<string, string | number>;

/** Keys that come as a `.one` / `.other` pair, named without the suffix. */
export type PluralKey = MessageKey extends infer K
  ? K extends `${infer Base}.other`
    ? Base
    : never
  : never;

/** A message to show: a catalog key, a plural key with a count, or org-provided text. */
export type MessageRef =
  | { key: MessageKey; params?: MessageParams }
  | { pluralKey: PluralKey; count: number; params?: MessageParams }
  | { text: string };

export interface Catalog {
  en: Record<MessageKey, string>;
  es: Partial<Record<MessageKey, string>>;
}

export const defaultCatalog: Catalog = { en, es };

export interface Translator {
  readonly locale: Locale;
  t(key: MessageKey, params?: MessageParams): string;
  plural(key: PluralKey, count: number, params?: MessageParams): string;
  message(ref: MessageRef): string;
  has(key: string): key is MessageKey;
  formatNumber(value: number): string;
  /** `YYYY-MM-DD` or a Date, as "January 10, 2027", or with the weekday when style is full. */
  formatDate(value: string | Date, style?: 'long' | 'full'): string;
  /** `HH:MM` (24-hour), as the locale writes times, such as "9:00 AM". */
  formatTime(value: string): string;
  /**
   * A moment from the org (ISO 8601, such as 2027-03-06T15:00:00.000Z) in the
   * reader's time zone, such as "Mar 6, 2027, 9:00 AM". Never shows the raw value.
   */
  formatDateTime(value: string | Date): string;
  /** Two `HH:MM` times as a range, such as "9:00 AM – 12:00 PM". */
  formatTimeRange(start: string, end: string): string;
  /** 0 is Sunday, 6 is Saturday. */
  weekdayName(day: number): string;
  formatList(items: string[]): string;
}

export class MissingMessageError extends Error {}

export interface TranslatorOptions {
  /** Throw on a missing key or placeholder instead of falling back. Tests use this. */
  strict?: boolean;
  catalog?: Catalog;
}

/** Parses `YYYY-MM-DD` as a local calendar date (no time zone shift). */
export function parseLocalDate(value: string): Date | null {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!match) return null;
  const [, y, m, d] = match.map(Number) as [number, number, number, number];
  const date = new Date(y, m - 1, d);
  if (
    date.getFullYear() !== y ||
    date.getMonth() !== m - 1 ||
    date.getDate() !== d
  ) {
    return null;
  }
  return date;
}

/** Reads an ISO 8601 moment (or a Date); null when it is not one. */
export function parseMoment(value: string | Date): Date | null {
  const date =
    value instanceof Date
      ? value
      : /^\d{4}-\d{2}-\d{2}T/.test(value)
        ? new Date(value)
        : parseLocalDate(value);
  return date && !Number.isNaN(date.getTime()) ? date : null;
}

/** Reads `HH:MM` (24-hour) as a time on a fixed day, for formatting. */
function parseTime(value: string): Date | null {
  const match = /^(\d{2}):(\d{2})$/.exec(value);
  if (!match) return null;
  return new Date(2000, 0, 1, Number(match[1]), Number(match[2]));
}

/** Formats a local Date as `YYYY-MM-DD`. */
export function toIsoDate(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function createTranslator(
  locale: Locale,
  options: TranslatorOptions = {}
): Translator {
  const catalog = options.catalog ?? defaultCatalog;
  const strict = options.strict ?? false;
  const numberFormat = new Intl.NumberFormat(locale);
  const pluralRules = new Intl.PluralRules(locale);
  const dateFormat = new Intl.DateTimeFormat(locale, { dateStyle: 'long' });
  const fullDateFormat = new Intl.DateTimeFormat(locale, { dateStyle: 'full' });
  const dateTimeFormat = new Intl.DateTimeFormat(locale, {
    dateStyle: 'medium',
    timeStyle: 'short',
  });
  const timeFormat = new Intl.DateTimeFormat(locale, {
    hour: 'numeric',
    minute: '2-digit',
  });
  const weekdayFormat = new Intl.DateTimeFormat(locale, { weekday: 'long' });
  const listFormat = new Intl.ListFormat(locale, {
    style: 'long',
    type: 'conjunction',
  });

  const has = (key: string): key is MessageKey => key in catalog.en;

  const lookup = (key: string): string => {
    const local =
      locale === 'en' ? undefined : catalog[locale][key as MessageKey];
    const text = local ?? catalog.en[key as MessageKey];
    if (text === undefined) {
      if (strict) throw new MissingMessageError(`No message for key "${key}".`);
      return key;
    }
    return text;
  };

  const interpolate = (key: string, template: string, params?: MessageParams) =>
    template.replace(/\{(\w+)\}/g, (match, name: string) => {
      const value = params?.[name];
      if (value === undefined) {
        if (strict) {
          throw new MissingMessageError(
            `Message "${key}" needs a value for {${name}}.`
          );
        }
        return match;
      }
      return typeof value === 'number' ? numberFormat.format(value) : value;
    });

  const t = (key: MessageKey, params?: MessageParams) =>
    interpolate(key, lookup(key), params);

  const plural = (key: PluralKey, count: number, params?: MessageParams) => {
    const category = pluralRules.select(count);
    const specific = `${key}.${category}`;
    const chosen = has(specific) ? specific : `${key}.other`;
    return interpolate(chosen, lookup(chosen), { count, ...params });
  };

  return {
    locale,
    t,
    plural,
    has,
    message(ref) {
      if ('text' in ref) return ref.text;
      if ('pluralKey' in ref)
        return plural(ref.pluralKey, ref.count, ref.params);
      return t(ref.key, ref.params);
    },
    formatNumber: value => numberFormat.format(value),
    formatDate(value, style = 'long') {
      const date = parseMoment(value);
      if (!date) return String(value);
      return (style === 'full' ? fullDateFormat : dateFormat).format(date);
    },
    formatTime(value) {
      const time = parseTime(value);
      return time ? timeFormat.format(time) : value;
    },
    formatDateTime(value) {
      const date = parseMoment(value);
      return date ? dateTimeFormat.format(date) : String(value);
    },
    formatTimeRange(start, end) {
      const from = parseTime(start);
      const to = parseTime(end);
      if (!from || !to || to < from) return `${start}–${end}`;
      return timeFormat.formatRange(from, to);
    },
    // 2000-01-02 was a Sunday.
    weekdayName: day => weekdayFormat.format(new Date(2000, 0, 2 + day)),
    formatList: items => listFormat.format(items),
  };
}
