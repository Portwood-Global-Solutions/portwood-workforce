import type { PortalPageRoute } from '@/portal/navigation';
import { SwapAShiftScreen } from './SwapAShiftScreen';

/** {{site}}/#/swaps, for signed-in people, in the portal menu. */
export const route: PortalPageRoute = {
  path: 'swaps',
  access: 'signedIn',
  element: <SwapAShiftScreen />,
  menu: { labelKey: 'swaps.portal.menu', icon: 'repeat', order: 40 },
};
