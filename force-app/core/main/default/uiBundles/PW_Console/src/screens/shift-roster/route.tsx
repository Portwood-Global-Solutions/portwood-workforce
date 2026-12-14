import { useSearchParams } from 'react-router';
import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { ShiftRosterScreen } from './ShiftRosterScreen';

function ShiftRoster() {
  const [params] = useSearchParams();
  return (
    <ShiftRosterScreen
      client={useConsoleClient()}
      shiftId={params.get('shift')}
    />
  );
}

/** The roster of one shift (#/shifts/roster?shift=<Id>), card ASG-003. Opened from a shift, so not in the menu. */
export const route: ConsoleScreenRoute = {
  path: 'shifts/roster',
  help: 'fill-a-shift',
  element: <ShiftRoster />,
};
