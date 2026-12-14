import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { SignedWaiversScreen } from './SignedWaiversScreen';
import { SIGNED_HELP } from './signedWaivers';

function SignedWaivers() {
  return <SignedWaiversScreen client={useConsoleClient()} />;
}

/** Signed waivers (#/waivers/signed), card WVR-004. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'waivers/signed',
    help: SIGNED_HELP,
    element: <SignedWaivers />,
    menu: {
      section: 'people',
      labelKey: 'signedWaivers.menu',
      icon: 'check',
      order: 65,
    },
  },
];
