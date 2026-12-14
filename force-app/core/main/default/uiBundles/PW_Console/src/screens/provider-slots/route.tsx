import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ProviderSlotsScreen } from './ProviderSlotsScreen';
import { SETUP_WIZARD_ID, SLOTS_HELP } from './providerSlots';
import { SlotSetupScreen } from './SlotSetupScreen';

function Slots() {
  return <ProviderSlotsScreen client={useConsoleClient()} />;
}

function Setup() {
  return <SlotSetupScreen client={useConsoleClient()} />;
}

/** Providers (#/provider-slots) and Add a provider (#/provider-slots/setup), card PRV-005. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'provider-slots',
    help: SLOTS_HELP,
    element: <Slots />,
    menu: {
      section: 'setup',
      labelKey: 'slotsScreen.menu',
      icon: 'link',
      order: 40,
    },
  },
  {
    path: 'provider-slots/setup',
    help: SLOTS_HELP,
    element: <Setup />,
    wizardIds: [SETUP_WIZARD_ID],
  },
];
