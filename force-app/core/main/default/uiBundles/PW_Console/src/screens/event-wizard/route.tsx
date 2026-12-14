import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { EventsScreen } from './EventsScreen';
import { EventWizardScreen } from './EventWizardScreen';
import { EVENT_WIZARD_ID } from './eventWizard';

function Events() {
  return <EventsScreen client={useConsoleClient()} />;
}

function NewEvent() {
  return <EventWizardScreen client={useConsoleClient()} />;
}

/** Events (#/events) and New event (#/events/new), card EVT-004. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'events',
    help: 'create-an-event',
    element: <Events />,
    menu: {
      section: 'events',
      labelKey: 'events.list.title',
      icon: 'list',
      order: 10,
    },
  },
  {
    path: 'events/new',
    help: 'create-an-event',
    element: <NewEvent />,
    menu: {
      section: 'events',
      labelKey: 'events.menu.new',
      icon: 'add',
      order: 20,
    },
    wizardIds: [EVENT_WIZARD_ID],
  },
];
