import { usePortalClient } from '@/api/ApiProvider';
import type { PortalPageRoute } from '@/portal/navigation';
import { EventPage } from './EventPage';
import { EventsListPage } from './EventsListPage';
import { MyTicketsPage } from './MyTicketsPage';

function Events() {
  return <EventsListPage client={usePortalClient()} />;
}

function OneEvent() {
  return <EventPage client={usePortalClient()} />;
}

function Tickets() {
  return <MyTicketsPage client={usePortalClient()} />;
}

/**
 * Events (#/events) and one event (#/events/:eventId) are public and call
 * only public operations; My tickets (#/events/tickets) needs a session.
 * Card EVT-006.
 */
export const routes: PortalPageRoute[] = [
  {
    path: 'events',
    access: 'public',
    element: <Events />,
    menu: { labelKey: 'portalEvents.menu', icon: 'calendar', order: 20 },
  },
  {
    path: 'events/tickets',
    element: <Tickets />,
    menu: { labelKey: 'portalEvents.menu.tickets', icon: 'check', order: 40 },
  },
  { path: 'events/:eventId', access: 'public', element: <OneEvent /> },
];
