import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { I18nProvider, useI18n } from './I18nProvider';
import { detectLocale, toLocale } from './locale';

describe('locale', () => {
  it('maps language tags to the supported locales', () => {
    expect(toLocale('es-MX')).toBe('es');
    expect(toLocale('en_US')).toBe('en');
    expect(toLocale('fr')).toBeNull();
    expect(toLocale(undefined)).toBeNull();
  });

  it('prefers what Salesforce says, then the browser, then English', () => {
    expect(
      detectLocale({
        SFDC_ENV: { language: 'es' },
        navigator: { language: 'en-US' },
      })
    ).toBe('es');
    expect(detectLocale({ SFDC_ENV: { locale: 'es_US' } })).toBe('es');
    expect(
      detectLocale({
        navigator: { languages: ['fr-FR', 'es-ES'], language: 'fr-FR' },
      })
    ).toBe('es');
    expect(detectLocale({ navigator: { language: 'de' } })).toBe('en');
    expect(detectLocale({})).toBe('en');
  });
});

function Greeting() {
  const { t, locale } = useI18n();
  return <p data-locale={locale}>{t('common.shell.nav.home')}</p>;
}

describe('I18nProvider', () => {
  it('gives screens the translator and sets the page language', () => {
    render(
      <I18nProvider locale="es">
        <Greeting />
      </I18nProvider>
    );
    expect(screen.getByText('Inicio')).toHaveAttribute('data-locale', 'es');
    expect(document.documentElement.lang).toBe('es');
  });

  it('fails clearly without a provider', () => {
    expect(() => render(<Greeting />)).toThrow(/I18nProvider/);
  });
});
