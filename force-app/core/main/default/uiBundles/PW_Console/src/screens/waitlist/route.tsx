import { useSearchParams } from 'react-router';
import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { WaitlistScreen } from './WaitlistScreen';

function Waitlist() {
  const [params] = useSearchParams();
  return (
    <WaitlistScreen client={useConsoleClient()} shiftId={params.get('shift')} />
  );
}

/** The waitlist of one full shift (#/shifts/waitlist?shift=<Id>), card WTL-002. Opened from a shift, so not in the menu. */
export const route: ConsoleScreenRoute = {
  path: 'shifts/waitlist',
  element: <Waitlist />,
};
