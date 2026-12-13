import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router';
import type { PortalClient, TicketView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Card, Notice, Page, StatusBadge } from '@/ui';
import { SIGN_IN_PATH } from '@/portal/session';
import {
  canCancel,
  clock,
  isSignedOut,
  refusalKey,
  STATUS,
} from './portalEvents';
import './events.css';

type Loaded = TicketView[] | 'loading' | MessageKey;

/** My tickets (#/events/tickets): the signed-in volunteer's tickets and their codes. */
export function MyTicketsPage({ client }: { client: PortalClient }) {
  const { t, plural, formatDate, formatList, formatTime } = useI18n();
  const navigate = useNavigate();
  const [tickets, setTickets] = useState<Loaded>('loading');
  const [message, setMessage] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const refused = (problem: unknown): MessageKey | null => {
    if (isSignedOut(problem)) {
      void navigate(SIGN_IN_PATH);
      return null;
    }
    return refusalKey(problem);
  };

  useEffect(() => {
    let active = true;
    client.eventRegistration.listMyTickets().then(
      found => active && setTickets(found),
      (problem: unknown) => {
        if (!active) return;
        if (isSignedOut(problem)) void navigate(SIGN_IN_PATH);
        else setTickets(refusalKey(problem));
      }
    );
    return () => {
      active = false;
    };
  }, [client, navigate]);

  const cancel = (ticket: TicketView) => {
    setBusyId(ticket.registrationId);
    setMessage(null);
    client.eventRegistration
      .cancelMyRegistration({ registrationId: ticket.registrationId })
      .then(
        result => {
          setBusyId(null);
          setTickets(current =>
            Array.isArray(current)
              ? current.map(one =>
                  one.registrationId === ticket.registrationId
                    ? { ...one, status: result.status }
                    : one
                )
              : current
          );
          setMessage(
            t('portalEvents.tickets.cancelled', { name: ticket.eventName })
          );
        },
        (problem: unknown) => {
          setBusyId(null);
          const key = refused(problem);
          if (key) setMessage(t(key));
        }
      );
  };

  const body = () => {
    if (tickets === 'loading') {
      return (
        <Notice tone="info" role="status">
          {t('portalEvents.tickets.loading')}
        </Notice>
      );
    }
    if (!Array.isArray(tickets)) {
      return (
        <Notice tone="danger" role="alert">
          {t(tickets)}
        </Notice>
      );
    }
    if (tickets.length === 0) return <p>{t('portalEvents.tickets.empty')}</p>;
    return tickets.map(ticket => (
      <Card
        key={ticket.registrationId}
        title={ticket.eventName}
        actions={
          canCancel(ticket.status) && (
            <Button
              icon="close"
              label={t('portalEvents.tickets.cancel')}
              aria-label={t('portalEvents.tickets.cancelNamed', {
                name: ticket.eventName,
              })}
              busy={busyId === ticket.registrationId}
              onClick={() => cancel(ticket)}
            />
          )
        }
      >
        <StatusBadge
          tone={STATUS[ticket.status].tone}
          label={t(STATUS[ticket.status].key)}
        />
        <p>
          {[
            formatDate(new Date(ticket.startsAt)),
            formatTime(clock(ticket.startsAt)),
            ticket.locationName,
          ]
            .filter(Boolean)
            .join(' · ')}
        </p>
        <p>
          {plural('portalEvents.tickets.people', ticket.partySize, {
            names: formatList(ticket.attendeeNames),
          })}
        </p>
        {ticket.status === 'Registered' && ticket.ticketCode && (
          <dl>
            <dt>{t('portalEvents.tickets.code')}</dt>
            <dd className="pw-portal-events__code">{ticket.ticketCode}</dd>
          </dl>
        )}
      </Card>
    ));
  };

  return (
    <Page
      title={t('portalEvents.tickets.title')}
      intro={t('portalEvents.tickets.intro')}
    >
      <div role="status">
        {message && <Notice tone="success">{message}</Notice>}
      </div>
      {body()}
    </Page>
  );
}
