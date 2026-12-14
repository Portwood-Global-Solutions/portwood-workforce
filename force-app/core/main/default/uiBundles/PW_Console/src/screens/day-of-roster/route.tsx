import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { DayOfRosterScreen } from './DayOfRosterScreen';
import { CLOSE_OUT_WIZARD_ID } from './dayOfRoster';

function Today() {
  return <DayOfRosterScreen client={useConsoleClient()} />;
}

/** Today (#/today), card HRS-004: the day-of roster and the Close out wizard. */
export const route: ConsoleScreenRoute = {
  path: 'today',
  help: 'check-people-in-on-the-day',
  element: <Today />,
  menu: {
    section: 'hours',
    labelKey: 'dayOfRoster.title',
    icon: 'check',
    order: 10,
  },
  wizardIds: [CLOSE_OUT_WIZARD_ID],
};
