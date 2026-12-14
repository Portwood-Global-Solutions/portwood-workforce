import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { SettingsScreen } from './SettingsScreen';
import { SETTINGS_WIZARD_ID } from './settingsWizard';

function Settings() {
  return <SettingsScreen client={useConsoleClient()} />;
}

/** Settings (#/settings), card SET-005. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'settings',
    help: 'change-portwood-settings',
    element: <Settings />,
    menu: {
      section: 'setup',
      labelKey: 'settingsScreen.menu',
      icon: 'list',
      order: 20,
    },
    wizardIds: [SETTINGS_WIZARD_ID],
  },
];
