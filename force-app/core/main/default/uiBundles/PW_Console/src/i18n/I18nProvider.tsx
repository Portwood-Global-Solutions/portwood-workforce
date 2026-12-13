import {
  createContext,
  useContext,
  useEffect,
  useMemo,
  type ReactNode,
} from 'react';
import {
  createTranslator,
  type Locale,
  type Translator,
  type TranslatorOptions,
} from './translator';

const I18nContext = createContext<Translator | null>(null);

export interface I18nProviderProps extends TranslatorOptions {
  locale: Locale;
  children: ReactNode;
}

export function I18nProvider({
  locale,
  strict,
  catalog,
  children,
}: I18nProviderProps) {
  const translator = useMemo(
    () => createTranslator(locale, { strict, catalog }),
    [locale, strict, catalog]
  );
  // Screen readers pick their voice from the page language.
  useEffect(() => {
    document.documentElement.lang = locale;
  }, [locale]);
  return (
    <I18nContext.Provider value={translator}>{children}</I18nContext.Provider>
  );
}

/** The translator for the current locale. */
export function useI18n(): Translator {
  const translator = useContext(I18nContext);
  if (!translator) throw new Error('useI18n needs an I18nProvider above it.');
  return translator;
}
