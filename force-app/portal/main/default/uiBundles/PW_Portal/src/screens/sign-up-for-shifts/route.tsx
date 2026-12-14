import type { PortalPageRoute } from '@/portal/navigation';
import { SignUpForShiftsScreen } from './SignUpForShiftsScreen';

/** {{site}}/#/shifts, for signed-in volunteers, in the portal menu. */
export const route: PortalPageRoute = {
  path: 'shifts',
  access: 'signedIn',
  element: <SignUpForShiftsScreen />,
  menu: { labelKey: 'signUp.menu', icon: 'calendar', order: 20 },
};
