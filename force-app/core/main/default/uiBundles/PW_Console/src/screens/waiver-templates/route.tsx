import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { WaiversScreen } from './WaiversScreen';
import { WaiverWizardScreen } from './WaiverWizardScreen';
import { WAIVER_WIZARD_HELP, WAIVER_WIZARD_ID } from './waiverWizard';

function Waivers() {
  return <WaiversScreen client={useConsoleClient()} />;
}

function NewWaiver() {
  return <WaiverWizardScreen client={useConsoleClient()} />;
}

/** Waivers (#/waivers) and New waiver (#/waivers/new), card WVR-003. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'waivers',
    help: WAIVER_WIZARD_HELP,
    element: <Waivers />,
    menu: {
      section: 'people',
      labelKey: 'waivers.list.title',
      icon: 'waiver',
      order: 63,
    },
  },
  {
    path: 'waivers/new',
    help: WAIVER_WIZARD_HELP,
    element: <NewWaiver />,
    menu: {
      section: 'people',
      labelKey: 'waivers.menu.new',
      icon: 'add',
      order: 64,
    },
    wizardIds: [WAIVER_WIZARD_ID],
  },
];
