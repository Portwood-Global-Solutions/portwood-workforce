import type { PortalPageRoute } from '@/portal/navigation';
import { MyCommitmentsScreen } from './MyCommitmentsScreen';

/** {{site}}/#/my-commitments, for signed-in volunteers, in the portal menu (card PLC-003). */
export const route: PortalPageRoute = {
  path: 'my-commitments',
  access: 'signedIn',
  element: <MyCommitmentsScreen />,
  menu: { labelKey: 'myCommitments.menu', icon: 'repeat', order: 45 },
};
