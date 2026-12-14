import type { PortalPageRoute } from '@/portal/navigation';
import { ApplyScreen } from './ApplyScreen';

/** The public Apply page at #/apply/:slug. Card INT-005. */
export const route: PortalPageRoute = {
  path: 'apply/:slug',
  access: 'public',
  element: <ApplyScreen />,
};
