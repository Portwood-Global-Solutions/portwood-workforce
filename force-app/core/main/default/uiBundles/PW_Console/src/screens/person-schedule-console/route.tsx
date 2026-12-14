import { useParams } from 'react-router';
import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { PersonScheduleScreen } from './PersonScheduleScreen';

function PersonSchedule() {
  const { contactId = '' } = useParams();
  return (
    <PersonScheduleScreen
      key={contactId}
      client={useConsoleClient()}
      contactId={contactId}
    />
  );
}

/** One person's schedule (#/people/<contactId>/schedule), card ASG-009. Opened from a Contact, so not in the menu. */
export const route: ConsoleScreenRoute = {
  path: 'people/:contactId/schedule',
  help: 'see-a-person-schedule-in-the-console',
  element: <PersonSchedule />,
};
