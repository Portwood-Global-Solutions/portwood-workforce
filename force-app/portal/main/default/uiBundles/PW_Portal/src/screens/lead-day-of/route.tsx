import type { PortalPageRoute } from '@/portal/navigation';
import { LeadDayOfScreen } from './LeadDayOfScreen';

/** {{site}}/#/lead/today (?shift=<id> opens one shift), for shift leads, in the portal menu as Lead tools. */
export const route: PortalPageRoute = {
  path: 'lead/today',
  access: 'lead',
  element: <LeadDayOfScreen />,
  menu: { labelKey: 'leadDayOf.menu', icon: 'people', order: 60 },
};
