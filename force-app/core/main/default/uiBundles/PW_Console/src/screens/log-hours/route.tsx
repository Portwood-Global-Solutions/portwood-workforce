import type { ConsoleScreenRoute } from '@/console/navigation';
import { LogHoursScreen } from './LogHoursScreen';
import { LOG_HOURS_ID } from './logHoursWizard';

/** Log hours, at #/hours/new, in the Hours menu after Approve hours. */
export const route: ConsoleScreenRoute = {
  path: 'hours/new',
  element: <LogHoursScreen />,
  menu: {
    section: 'hours',
    labelKey: 'hours.log.title',
    icon: 'clock',
    order: 20,
  },
  wizardIds: [LOG_HOURS_ID],
};
