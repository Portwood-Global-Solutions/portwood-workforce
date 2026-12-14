import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { CalendarScreen } from './CalendarScreen';

function Calendar() {
  return <CalendarScreen client={useConsoleClient()} />;
}

/** The shift Calendar (#/calendar), card SHF-006. */
export const route: ConsoleScreenRoute = {
  path: 'calendar',
  element: <Calendar />,
  help: 'manage-shifts-on-the-calendar',
  menu: {
    section: 'shifts',
    labelKey: 'calendar.menu',
    icon: 'calendar',
    order: 40,
  },
};
