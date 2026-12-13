import { describe, expect, it } from 'vitest';
import {
  createTranslator,
  MissingMessageError,
  parseLocalDate,
  toIsoDate,
  type Catalog,
} from './translator';

const catalog = {
  en: {
    'common.app.name': 'Portwood Console',
    'test.hello': 'Hello, {name}!',
    'test.count.one': '1 shift',
    'test.count.other': '{count} shifts',
    'test.only.other': '{count} things',
  },
  es: { 'test.hello': '¡Hola, {name}!' },
} as unknown as Catalog;

describe('createTranslator', () => {
  it('fills in values and formats numbers for the locale', () => {
    const i18n = createTranslator('en', { catalog });
    expect(i18n.t('test.hello' as never, { name: 'Ana' })).toBe('Hello, Ana!');
    expect(i18n.plural('test.count' as never, 1)).toBe('1 shift');
    expect(i18n.plural('test.count' as never, 1200)).toBe('1,200 shifts');
    expect(i18n.plural('test.only' as never, 1)).toBe('1 things');
  });

  it('uses Spanish when it has it and English when it does not', () => {
    const i18n = createTranslator('es', { catalog });
    expect(i18n.t('test.hello' as never, { name: 'Ana' })).toBe('¡Hola, Ana!');
    expect(i18n.t('common.app.name')).toBe('Portwood Console');
    expect(i18n.formatNumber(1200.5)).toBe('1200,5');
  });

  it('shows the key when a message is missing, and throws in strict mode', () => {
    expect(createTranslator('en', { catalog }).t('missing.key' as never)).toBe(
      'missing.key'
    );
    expect(() =>
      createTranslator('en', { catalog, strict: true }).t(
        'missing.key' as never
      )
    ).toThrow(MissingMessageError);
    expect(createTranslator('en', { catalog }).t('test.hello' as never)).toBe(
      'Hello, {name}!'
    );
    expect(() =>
      createTranslator('en', { catalog, strict: true }).t('test.hello' as never)
    ).toThrow(/needs a value/);
  });

  it('reads message references', () => {
    const i18n = createTranslator('en', { catalog });
    expect(i18n.message({ text: 'As is' })).toBe('As is');
    expect(
      i18n.message({ key: 'test.hello' as never, params: { name: 'Bo' } })
    ).toBe('Hello, Bo!');
    expect(i18n.message({ pluralKey: 'test.count' as never, count: 2 })).toBe(
      '2 shifts'
    );
    expect(i18n.has('test.hello')).toBe(true);
    expect(i18n.has('nope')).toBe(false);
  });

  it('formats dates, times, weekdays, and lists for the locale', () => {
    const en = createTranslator('en');
    expect(en.formatDate('2027-01-09')).toBe('January 9, 2027');
    expect(en.formatDate('2027-01-09', 'full')).toBe(
      'Saturday, January 9, 2027'
    );
    expect(en.formatDate(new Date(2027, 1, 1))).toBe('February 1, 2027');
    expect(en.formatDate('not a date')).toBe('not a date');
    expect(en.formatTime('09:00')).toMatch(/^9:00\sAM$/);
    expect(en.formatTime('9am')).toBe('9am');
    expect(en.formatTimeRange('09:00', '12:00')).toMatch(
      /^9:00\sAM\s–\s12:00\sPM$/
    );
    expect(en.formatTimeRange('13:00', '15:30')).toMatch(/^1:00\s–\s3:30\sPM$/);
    expect(en.formatTimeRange('12:00', '09:00')).toBe('12:00–09:00');
    expect(en.weekdayName(0)).toBe('Sunday');
    expect(en.weekdayName(6)).toBe('Saturday');
    expect(en.formatList(['a', 'b', 'c'])).toBe('a, b, and c');
    const es = createTranslator('es');
    expect(es.weekdayName(6)).toBe('sábado');
    expect(es.formatDate('2027-01-09')).toBe('9 de enero de 2027');
  });
});

describe('local dates', () => {
  it('reads and writes YYYY-MM-DD in local time', () => {
    const date = parseLocalDate('2027-03-14');
    expect(date?.getFullYear()).toBe(2027);
    expect(date?.getMonth()).toBe(2);
    expect(date?.getDate()).toBe(14);
    expect(toIsoDate(new Date(2027, 0, 5))).toBe('2027-01-05');
  });

  it('rejects dates that do not exist', () => {
    expect(parseLocalDate('2027-02-30')).toBeNull();
    expect(parseLocalDate('2027-13-01')).toBeNull();
    expect(parseLocalDate('soon')).toBeNull();
  });
});
