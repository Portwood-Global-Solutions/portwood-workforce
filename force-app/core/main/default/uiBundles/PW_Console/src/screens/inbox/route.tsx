import { useConsoleClient } from '@/api/ApiProvider';
import type { ConsoleScreenRoute } from '@/console/navigation';
import { InboxScreen } from './InboxScreen';

function Inbox() {
  return <InboxScreen client={useConsoleClient()} />;
}

/** The inbox (#/inbox), card MSG-005; #/messages/inbox opens it too, for the article's links. */
export const routes: ConsoleScreenRoute[] = [
  {
    path: 'inbox',
    help: 'answer-volunteer-replies',
    element: <Inbox />,
    menu: {
      section: 'messages',
      labelKey: 'inbox.menu',
      icon: 'inbox',
      order: 20,
    },
  },
  {
    path: 'messages/inbox',
    element: <Inbox />,
    help: 'answer-volunteer-replies',
  },
];
