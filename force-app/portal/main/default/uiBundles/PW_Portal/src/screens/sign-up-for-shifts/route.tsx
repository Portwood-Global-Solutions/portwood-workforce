import type { PortalPageRoute } from '@/portal/navigation';
import { SignUpForShiftsScreen } from './SignUpForShiftsScreen';
import { keepLinkFromAddress } from './shiftLink';

// An emailed shift link (#/shifts?shift=…&on=…) waits in this tab before the
// portal sends a signed-out person to Sign in, so the shift opens after.
keepLinkFromAddress();

/** {{site}}/#/shifts, for signed-in volunteers, in the portal menu. */
export const route: PortalPageRoute = {
  path: 'shifts',
  access: 'signedIn',
  element: <SignUpForShiftsScreen />,
  menu: { labelKey: 'signUp.menu', icon: 'calendar', order: 20 },
};
