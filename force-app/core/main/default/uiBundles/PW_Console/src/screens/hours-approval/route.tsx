import type { ConsoleScreenRoute } from '@/console/navigation';
import { HoursApprovalScreen } from './HoursApprovalScreen';

/** Approve hours, at #/hours/approve, first in the Hours menu. */
export const route: ConsoleScreenRoute = {
  path: 'hours/approve',
  element: <HoursApprovalScreen />,
  menu: {
    section: 'hours',
    labelKey: 'hours.approval.title',
    icon: 'check',
    order: 10,
  },
};
