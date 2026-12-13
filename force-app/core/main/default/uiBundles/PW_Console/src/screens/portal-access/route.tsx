import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { PortalAccessScreen } from './PortalAccessScreen';

function PortalAccess() {
  return <PortalAccessScreen client={useConsoleClient()} />;
}

/** Portal access (#/portal-access), card IDN-003. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'portal-access',
    element: <PortalAccess />,
    menu: {
      section: 'people',
      labelKey: 'portalAccess.title',
      icon: 'people',
      order: 80,
    },
  },
];
