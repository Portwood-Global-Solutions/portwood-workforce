import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router';
import type { PortalClient, PublicEventView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Card, Notice, Page } from '@/ui';
import { clock, EVENTS_PATH, refusalKey } from './portalEvents';
import { RegisterForm } from './RegisterForm';
import './events.css';

/** Parts after a name, each after a middle dot. */
function joined(parts: (string | null | undefined)[]): string {
  return parts
    .filter(Boolean)
    .map(part => ` · ${part}`)
    .join('');
}

/** One event (#/events/:eventId): details, tickets, agenda, and sign-up. getPublicEvent is public. */
export function EventPage({ client }: { client: PortalClient }) {
  const i18n = useI18n();
  const { t, formatDate, formatNumber, formatTimeRange } = i18n;
  const { eventId = '' } = useParams();
  const [event, setEvent] = useState<PublicEventView | null>(null);
  const [refusal, setRefusal] = useState<MessageKey | null>(null);

  useEffect(() => {
    let active = true;
    client.eventRegistration.getPublicEvent({ eventId }).then(
      found => {
        if (!active) return;
        setEvent(found);
        setRefusal(null);
      },
      (problem: unknown) => active && setRefusal(refusalKey(problem))
    );
    return () => {
      active = false;
    };
  }, [client, eventId]);

  const back = <Link to={EVENTS_PATH}>{t('portalEvents.event.back')}</Link>;
  if (refusal) {
    return (
      <Page title={t('portalEvents.list.title')}>
        <Notice tone="danger" role="alert">
          {t(refusal)}
        </Notice>
        {back}
      </Page>
    );
  }
  if (!event) {
    return (
      <Page title={t('portalEvents.list.title')}>
        <Notice tone="info" role="status">
          {t('portalEvents.event.loading')}
        </Notice>
      </Page>
    );
  }

  const when = `${formatDate(new Date(event.startsAt))}, ${formatTimeRange(
    clock(event.startsAt),
    clock(event.endsAt)
  )}`;
  const where =
    event.locationName ??
    (event.virtualEvent ? t('portalEvents.list.online') : null);
  const price = (amount: number) =>
    amount > 0 ? formatNumber(amount) : t('portalEvents.event.free');

  return (
    <Page title={event.name} intro={where ? `${when} · ${where}` : when}>
      {back}
      {event.descriptionHtml && (
        <p className="pw-portal-events__description">{event.descriptionHtml}</p>
      )}
      <Card title={t('portalEvents.event.tickets')}>
        <ul className="pw-portal-events__list">
          {event.ticketTypes.map(ticket => (
            <li key={ticket.ticketTypeId}>
              <strong>{ticket.name}</strong>
              {joined([
                price(ticket.price),
                ticket.minimumAge
                  ? t('portalEvents.event.minimumAge', {
                      age: ticket.minimumAge,
                    })
                  : null,
              ])}
            </li>
          ))}
        </ul>
      </Card>
      {event.sessions.length > 0 && (
        <Card title={t('portalEvents.event.agenda')}>
          <ul className="pw-portal-events__list">
            {event.sessions.map(session => (
              <li key={session.sessionId}>
                <strong>{session.name}</strong>
                {joined([
                  formatTimeRange(
                    clock(session.startsAt),
                    clock(session.endsAt)
                  ),
                  session.room,
                ])}
              </li>
            ))}
          </ul>
        </Card>
      )}
      {event.ticketTypes.length > 0 && (
        <RegisterForm key={event.eventId} client={client} event={event} />
      )}
    </Page>
  );
}
