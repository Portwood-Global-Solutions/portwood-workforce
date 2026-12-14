import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ImportWizardScreen } from './ImportWizardScreen';
import { IMPORT_WIZARD_HELP, IMPORT_WIZARD_ID } from './importWizard';

function ImportWizard() {
  return <ImportWizardScreen client={useConsoleClient()} />;
}

/** Import from a spreadsheet (#/import), card MIG-003. */
export const route: ConsoleScreenRoute = {
  path: 'import',
  help: IMPORT_WIZARD_HELP,
  element: <ImportWizard />,
  menu: {
    section: 'setup',
    labelKey: 'importWizard.menu.title',
    icon: 'upload',
    order: 50,
  },
  wizardIds: [IMPORT_WIZARD_ID],
};
