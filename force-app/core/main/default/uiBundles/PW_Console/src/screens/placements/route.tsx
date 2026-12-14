import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { PlacementsScreen } from './PlacementsScreen';
import { PlacementWizardScreen } from './PlacementWizardScreen';
import { PLACEMENT_WIZARD_ID, PLACEMENTS_HELP } from './placementWizard';

function Placements() {
  return <PlacementsScreen client={useConsoleClient()} />;
}

function NewPlacement() {
  return <PlacementWizardScreen client={useConsoleClient()} />;
}

/** Placements (#/placements) and New placement (#/placements/new), card PLC-002. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'placements',
    help: PLACEMENTS_HELP,
    element: <Placements />,
    menu: {
      section: 'people',
      labelKey: 'placements.menu',
      icon: 'repeat',
      order: 65,
    },
  },
  {
    path: 'placements/new',
    help: PLACEMENTS_HELP,
    element: <NewPlacement />,
    wizardIds: [PLACEMENT_WIZARD_ID],
  },
];
