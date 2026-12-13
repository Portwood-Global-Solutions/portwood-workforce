import {
  render,
  type RenderOptions,
  type RenderResult,
} from '@testing-library/react';
import type { ReactElement, ReactNode } from 'react';
import {
  createMemoryRouter,
  MemoryRouter,
  RouterProvider,
  type RouteObject,
} from 'react-router';
import { ConsoleProviders } from '@/ConsoleApp';
import type { Locale } from '@/i18n';
import { createMockHelpAdapter, type HelpAdapter } from '@/ui';
import { createMockWizardAdapters, type WizardAdapters } from '@/wizard';

export interface TestProviderOptions {
  locale?: Locale;
  helpAdapter?: HelpAdapter;
  wizardAdapters?: WizardAdapters;
  /** Where the router starts, such as "/demo/new-shift-schedule". */
  route?: string;
}

/** The Console's providers with strict messages: a missing message key fails the test. */
export function TestProviders({
  locale = 'en',
  helpAdapter = createMockHelpAdapter(),
  wizardAdapters = createMockWizardAdapters(),
  route = '/',
  children,
}: TestProviderOptions & { children: ReactNode }) {
  return (
    <ConsoleProviders
      locale={locale}
      helpAdapter={helpAdapter}
      wizardAdapters={wizardAdapters}
      strictMessages
    >
      <MemoryRouter initialEntries={[route]}>{children}</MemoryRouter>
    </ConsoleProviders>
  );
}

/** Renders a component the way the Console would, inside its providers and a router. */
export function renderWithProviders(
  ui: ReactElement,
  options: TestProviderOptions & Omit<RenderOptions, 'wrapper'> = {}
): RenderResult {
  const { locale, helpAdapter, wizardAdapters, route, ...rest } = options;
  return render(ui, {
    wrapper: ({ children }) => (
      <TestProviders
        locale={locale}
        helpAdapter={helpAdapter}
        wizardAdapters={wizardAdapters}
        route={route}
      >
        {children}
      </TestProviders>
    ),
    ...rest,
  });
}

/** Renders a set of routes (such as the Console's) at a starting path. */
export function renderRoutes(
  routes: RouteObject[],
  options: TestProviderOptions = {}
): RenderResult & { router: ReturnType<typeof createMemoryRouter> } {
  const router = createMemoryRouter(routes, {
    initialEntries: [options.route ?? '/'],
  });
  const result = render(
    <ConsoleProviders
      locale={options.locale ?? 'en'}
      helpAdapter={options.helpAdapter ?? createMockHelpAdapter()}
      wizardAdapters={options.wizardAdapters ?? createMockWizardAdapters()}
      strictMessages
    >
      <RouterProvider router={router} />
    </ConsoleProviders>
  );
  return { ...result, router };
}
