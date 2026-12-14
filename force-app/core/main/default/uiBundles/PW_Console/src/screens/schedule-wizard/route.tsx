import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ScheduleWizardScreen } from './ScheduleWizardScreen';
import { SCHEDULE_WIZARD_ID } from './scheduleWizard';

function NewSchedule() {
  return <ScheduleWizardScreen client={useConsoleClient()} />;
}

/** New schedule (#/schedules/new), card SHF-005. */
export const route: ConsoleScreenRoute = {
  path: 'schedules/new',
  help: 'plan-a-recurring-schedule',
  element: <NewSchedule />,
  menu: {
    section: 'shifts',
    labelKey: 'schedules.menu.new',
    icon: 'repeat',
    order: 30,
  },
  wizardIds: [SCHEDULE_WIZARD_ID],
};
