import type { PortalPageRoute } from '@/portal/navigation';
import { MyProfileScreen } from './MyProfileScreen';
import { MY_PROFILE_PATH } from './myProfile';

/** My profile (#/profile), card IDN-005. Signed-in volunteers only. */
export const route: PortalPageRoute = {
  path: MY_PROFILE_PATH,
  element: <MyProfileScreen />,
  menu: { labelKey: 'myProfile.title', icon: 'people', order: 90 },
};
