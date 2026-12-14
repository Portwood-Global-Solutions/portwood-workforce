import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ProgramsScreen } from './ProgramsScreen';
import { ProgramWizardScreen } from './ProgramWizardScreen';
import { PROGRAM_WIZARD_ID } from './programWizard';

function Programs() {
  return <ProgramsScreen client={useConsoleClient()} />;
}

function NewProgram() {
  return <ProgramWizardScreen client={useConsoleClient()} />;
}

/** Programs (#/programs) and New program (#/programs/new), card SHF-004. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'programs',
    help: 'start-a-new-program',
    element: <Programs />,
    menu: {
      section: 'shifts',
      labelKey: 'programs.list.title',
      icon: 'list',
      order: 10,
    },
  },
  {
    path: 'programs/new',
    help: 'start-a-new-program',
    element: <NewProgram />,
    menu: {
      section: 'shifts',
      labelKey: 'programs.menu.new',
      icon: 'add',
      order: 20,
    },
    wizardIds: [PROGRAM_WIZARD_ID],
  },
];
