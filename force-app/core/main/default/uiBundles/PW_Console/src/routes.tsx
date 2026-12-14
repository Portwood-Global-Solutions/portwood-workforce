import { useMemo, type ReactNode } from 'react';
import type { RouteObject } from 'react-router';
import { ApiProvider } from '@/api/ApiProvider';
import { ConsoleLayout } from '@/console/ConsoleLayout';
import {
  ConsoleScreensContext,
  discoverScreenRoutes,
  type ConsoleScreenRoute,
} from '@/console/navigation';
import { CONSOLE_ROUTES } from '@/console/consoleUrls';
import { HomePage } from '@/pages/HomePage';
import { NotFoundPage } from '@/pages/NotFoundPage';
import { ShiftScheduleDemoPage } from '@/pages/ShiftScheduleDemoPage';
import { NEW_SHIFT_SCHEDULE_ID } from '@/demo/newShiftSchedule';
import { mockRequiredShiftFields } from '@/demo/shiftScheduleMock';
import {
  createStaticCustomFieldsAdapter,
  useWizardAdapters,
  WizardAdaptersContext,
} from '@/wizard';

/**
 * The Movement 0 demo keeps its sample Grant number field over the Console's
 * own adapters, and saves its drafts where every other wizard does.
 */
export function DemoAdapters({ children }: { children: ReactNode }) {
  const { drafts } = useWizardAdapters();
  const value = useMemo(
    () => ({
      drafts,
      customFields: createStaticCustomFieldsAdapter({
        PW_Shift__c: mockRequiredShiftFields,
      }),
    }),
    [drafts]
  );
  return (
    <WizardAdaptersContext.Provider value={value}>
      {children}
    </WizardAdaptersContext.Provider>
  );
}

/** The demo wizard: off Home and the menu, but its route stays for the CON-000 script. */
export const demoScreenRoute: ConsoleScreenRoute = {
  path: CONSOLE_ROUTES.newShiftScheduleDemo.slice(1),
  element: (
    <DemoAdapters>
      <ShiftScheduleDemoPage />
    </DemoAdapters>
  ),
  wizardIds: [NEW_SHIFT_SCHEDULE_ID],
  help: 'new-shift-schedule',
};

/**
 * Console routes, in the URL hash (<Console URL>#/programs/new). Each screen
 * folder brings its own route.tsx; the shell adds Home, the demo, and the
 * not-found page.
 */
export function createConsoleRoutes(
  screenRoutes: ConsoleScreenRoute[]
): RouteObject[] {
  const screens = [...screenRoutes, demoScreenRoute];
  return [
    {
      path: '/',
      element: (
        <ApiProvider>
          <ConsoleScreensContext.Provider value={screens}>
            <ConsoleLayout />
          </ConsoleScreensContext.Provider>
        </ApiProvider>
      ),
      children: [
        { index: true, element: <HomePage /> },
        ...screens.map(screen => ({
          path: screen.path,
          element: screen.element,
        })),
        { path: '*', element: <NotFoundPage /> },
      ],
    },
  ];
}

export const routes: RouteObject[] = createConsoleRoutes(
  discoverScreenRoutes()
);
