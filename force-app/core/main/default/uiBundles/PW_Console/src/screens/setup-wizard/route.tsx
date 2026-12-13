import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { SetupWizardScreen } from './SetupWizardScreen';
import { SETUP_WIZARD_ID } from './setupWizard';

function SetUpPortwood() {
  return <SetupWizardScreen client={useConsoleClient()} />;
}

/** Set up Portwood (#/setup), card SET-004. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'setup',
    element: <SetUpPortwood />,
    menu: {
      section: 'setup',
      labelKey: 'setupScreen.menu',
      icon: 'check',
      order: 10,
    },
    wizardIds: [SETUP_WIZARD_ID],
  },
];
