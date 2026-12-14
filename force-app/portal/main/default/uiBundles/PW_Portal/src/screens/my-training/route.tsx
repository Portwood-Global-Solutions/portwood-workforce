import type { PortalPageRoute } from '@/portal/navigation';
import { MyTrainingScreen } from './MyTrainingScreen';

/** {{site}}/#/training, for signed-in volunteers, in the portal menu (card TRN-005). */
export const route: PortalPageRoute = {
  path: 'training',
  access: 'signedIn',
  element: <MyTrainingScreen />,
  menu: { labelKey: 'myTraining.menu', icon: 'list', order: 50 },
};
