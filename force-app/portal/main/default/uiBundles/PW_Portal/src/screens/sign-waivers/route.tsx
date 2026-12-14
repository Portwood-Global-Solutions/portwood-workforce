import type { PortalPageRoute } from '@/portal/navigation';
import { SignWaiversScreen } from './SignWaiversScreen';
import { WAIVERS_PATH } from './signWaivers';

/** Waivers ({{site}}/#/waivers), card WVR-005. Signed-in volunteers only. */
export const route: PortalPageRoute = {
  path: WAIVERS_PATH,
  access: 'signedIn',
  element: <SignWaiversScreen />,
  menu: { labelKey: 'signWaivers.title', icon: 'waiver', order: 40 },
};
