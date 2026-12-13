import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router';
import { useSessionStore } from '@/api/ApiProvider';
import type { PortalClient, PublicEventView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Card, Notice, SelectField, TextField } from '@/ui';
import { usePortalViewer } from '@/portal/PortalLayout';
import { SIGN_IN_PATH, useSession } from '@/portal/session';
import {
  CHECK_EMAIL_KEY,
  defaultTicket,
  isSignedOut,
  missingAnswers,
  refusalKey,
  signUpRequest,
  TICKETS_PATH,
  type SignUpAnswers,
  type SignUpField,
} from './portalEvents';

interface Done {
  key: MessageKey;
  tickets: boolean;
}

/**
 * Sign up on an event page. A signed-in volunteer picks only a ticket
 * (registerMe); a guest gives a name and email (registerPublic, which sends
 * no session). A full event offers the waitlist.
 */
export function RegisterForm({
  client,
  event,
}: {
  client: PortalClient;
  event: PublicEventView;
}) {
  const { t, has } = useI18n();
  const navigate = useNavigate();
  const signedIn = useSession(useSessionStore()) !== null;
  const viewer = usePortalViewer();
  const [answers, setAnswers] = useState<SignUpAnswers>({
    firstName: '',
    lastName: '',
    email: '',
    ticketTypeId: defaultTicket(event),
  });
  const [missing, setMissing] = useState<SignUpField[]>([]);
  const [refusal, setRefusal] = useState<MessageKey | null>(null);
  const [done, setDone] = useState<Done | null>(null);
  const [busy, setBusy] = useState(false);
  const full = event.spotsLeft === 0;

  const set = (field: SignUpField) => (value: string) =>
    setAnswers(current => ({ ...current, [field]: value }));
  const error = (field: SignUpField) =>
    missing.includes(field) ? t('portalEvents.register.required') : undefined;

  const failed = (problem: unknown) => {
    setBusy(false);
    if (signedIn && isSignedOut(problem)) {
      void navigate(SIGN_IN_PATH);
      return;
    }
    setRefusal(refusalKey(problem));
  };

  const submit = (submitted: FormEvent) => {
    submitted.preventDefault();
    const blank = missingAnswers(answers, signedIn);
    setMissing(blank);
    setRefusal(null);
    if (blank.length > 0) return;
    setBusy(true);
    if (signedIn) {
      const who = viewer.status === 'signedIn' ? viewer.who : null;
      const mine = {
        ...answers,
        firstName: who?.firstName ?? '',
        lastName: who?.lastName ?? '',
      };
      client.eventRegistration
        .registerMe({ request: signUpRequest(event, mine, true) })
        .then(result => {
          setBusy(false);
          if (result.status === 'Waitlisted') {
            setDone({ key: 'portalEvents.register.waitlisted', tickets: true });
          } else if (result.paymentRequired) {
            setDone({ key: 'portalEvents.register.payment', tickets: true });
          } else {
            setDone({ key: 'portalEvents.register.registered', tickets: true });
          }
        }, failed);
      return;
    }
    client.eventRegistration
      .registerPublic({ request: signUpRequest(event, answers, false) })
      .then(answer => {
        setBusy(false);
        const key = has(answer.messageKey)
          ? answer.messageKey
          : CHECK_EMAIL_KEY;
        setDone({ key, tickets: false });
      }, failed);
  };

  if (done) {
    return (
      <Card title={t('portalEvents.register.title')}>
        <Notice tone="success" role="status">
          {t(done.key)}
        </Notice>
        {done.tickets && (
          <Link to={TICKETS_PATH}>
            {t('portalEvents.register.ticketsLink')}
          </Link>
        )}
      </Card>
    );
  }

  return (
    <Card title={t('portalEvents.register.title')}>
      <form className="pw-portal-events__form" onSubmit={submit} noValidate>
        {signedIn && <p>{t('portalEvents.register.signedInHint')}</p>}
        {full && (
          <Notice tone="warning">{t('portalEvents.register.full')}</Notice>
        )}
        {refusal && (
          <Notice tone="danger" role="alert">
            {t(refusal)}
          </Notice>
        )}
        {!signedIn && (
          <>
            <TextField
              name="firstName"
              label={t('portalEvents.register.firstName')}
              value={answers.firstName}
              onChange={set('firstName')}
              maxLength={40}
              autoComplete="given-name"
              required
              error={error('firstName')}
            />
            <TextField
              name="lastName"
              label={t('portalEvents.register.lastName')}
              value={answers.lastName}
              onChange={set('lastName')}
              maxLength={80}
              autoComplete="family-name"
              required
              error={error('lastName')}
            />
            <TextField
              name="email"
              type="email"
              label={t('portalEvents.register.email')}
              hint={t('portalEvents.register.emailHint')}
              value={answers.email}
              onChange={set('email')}
              maxLength={80}
              autoComplete="email"
              required
              error={error('email')}
            />
          </>
        )}
        {event.ticketTypes.length > 1 && (
          <SelectField
            name="ticketTypeId"
            label={t('portalEvents.register.ticket')}
            value={answers.ticketTypeId}
            onChange={set('ticketTypeId')}
            options={event.ticketTypes.map(ticket => ({
              value: ticket.ticketTypeId,
              label: ticket.name,
            }))}
            required
            error={error('ticketTypeId')}
          />
        )}
        <Button
          type="submit"
          variant="go"
          icon={full ? 'clock' : 'check'}
          label={t(
            full ? 'portalEvents.register.waitlist' : 'portalEvents.register.go'
          )}
          busy={busy}
          busyLabel={t('portalEvents.register.busy')}
        />
      </form>
    </Card>
  );
}
