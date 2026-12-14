import type { PortalPageRoute } from '@/portal/navigation';
import { MyScheduleScreen } from './MyScheduleScreen';

/** {{site}}/#/schedule, for signed-in volunteers, in the portal menu. */
export const route: PortalPageRoute = {
  path: 'schedule',
  access: 'signedIn',
  element: <MyScheduleScreen />,
  menu: { labelKey: 'mySchedule.menu', icon: 'clock', order: 30 },
};
