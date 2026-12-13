import { useMemo, type ReactNode } from 'react';
import { createHashRouter, RouterProvider } from 'react-router';
import { I18nProvider, type Locale } from '@/i18n';
import { HelpProvider, ToastProvider, type HelpAdapter } from '@/ui';
import { WizardAdaptersContext, type WizardAdapters } from '@/wizard';
import { routes } from './routes';

export interface ConsoleProvidersProps {
  locale: Locale;
  helpAdapter: HelpAdapter;
  wizardAdapters: WizardAdapters;
  /** Throw on a missing message (tests). */
  strictMessages?: boolean;
  children: ReactNode;
}

/** Everything a Console screen expects above it. */
export function ConsoleProviders({
  locale,
  helpAdapter,
  wizardAdapters,
  strictMessages,
  children,
}: ConsoleProvidersProps) {
  return (
    <I18nProvider locale={locale} strict={strictMessages}>
      <ToastProvider>
        <HelpProvider adapter={helpAdapter}>
          <WizardAdaptersContext.Provider value={wizardAdapters}>
            {children}
          </WizardAdaptersContext.Provider>
        </HelpProvider>
      </ToastProvider>
    </I18nProvider>
  );
}

export type ConsoleAppProps = Omit<ConsoleProvidersProps, 'children'>;

/** The Console: providers plus the hash router. */
export function ConsoleApp(props: ConsoleAppProps) {
  const router = useMemo(() => createHashRouter(routes), []);
  return (
    <ConsoleProviders {...props}>
      <RouterProvider router={router} />
    </ConsoleProviders>
  );
}
