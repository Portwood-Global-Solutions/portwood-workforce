import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { V4sMigrationScreen } from './V4sMigrationScreen';
import { V4S_WIZARD_HELP, V4S_WIZARD_ID } from './v4sMigration';

function V4sMigration() {
  return <V4sMigrationScreen client={useConsoleClient()} />;
}

/** Move from Volunteers for Salesforce (#/v4s-migration), card MIG-004. */
export const route: ConsoleScreenRoute = {
  path: 'v4s-migration',
  help: V4S_WIZARD_HELP,
  element: <V4sMigration />,
  menu: {
    section: 'setup',
    labelKey: 'v4sMigration.menu.title',
    icon: 'upload',
    order: 60,
  },
  wizardIds: [V4S_WIZARD_ID],
};
