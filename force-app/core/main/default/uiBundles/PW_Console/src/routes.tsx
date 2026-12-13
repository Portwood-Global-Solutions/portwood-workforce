import type { RouteObject } from 'react-router';
import { ConsoleLayout } from '@/console/ConsoleLayout';
import { HomePage } from '@/pages/HomePage';
import { NotFoundPage } from '@/pages/NotFoundPage';
import { ShiftScheduleDemoPage } from '@/pages/ShiftScheduleDemoPage';

/** Console routes. They live in the URL hash: <Console URL>#/demo/new-shift-schedule. */
export const routes: RouteObject[] = [
  {
    path: '/',
    element: <ConsoleLayout />,
    children: [
      { index: true, element: <HomePage /> },
      { path: 'demo/new-shift-schedule', element: <ShiftScheduleDemoPage /> },
      { path: '*', element: <NotFoundPage /> },
    ],
  },
];
