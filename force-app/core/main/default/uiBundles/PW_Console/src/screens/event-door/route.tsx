import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { EventDoorScreen } from './EventDoorScreen';

function Door() {
  return <EventDoorScreen client={useConsoleClient()} />;
}

/** Door (#/events/door), card EVT-005. `?event=<id>` opens one event's door. */
export const route: ConsoleScreenRoute = {
  path: 'events/door',
  help: 'check-people-in-at-an-event',
  element: <Door />,
  menu: {
    section: 'events',
    labelKey: 'eventDoor.menu',
    icon: 'check',
    order: 30,
  },
};
