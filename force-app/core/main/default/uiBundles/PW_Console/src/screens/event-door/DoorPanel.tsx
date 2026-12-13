import { useEffect, useState, type FormEvent } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  EventView,
  RegistrationResult,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Card, Notice, StatTile, TextField } from '@/ui';
import {
  clock,
  scanMessage,
  TICKET_CODE_MAX,
  type ScanMessage,
  type TicketChoice,
  type TicketLoader,
} from './eventDoor';
import { WalkUpDialog } from './WalkUpDialog';

export interface DoorPanelProps {
  client: ConsoleClient;
  event: EventView;
  loadTickets: TicketLoader;
}

/** One event's door: the counts, the scan box, and Add walk-up. */
export function DoorPanel({ client, event, loadTickets }: DoorPanelProps) {
  const i18n = useI18n();
  const { t, formatNumber, formatTimeRange } = i18n;
  const [checkedIn, setCheckedIn] = useState(event.checkedIn);
  const [registered, setRegistered] = useState(event.registered);
  const [code, setCode] = useState('');
  const [codeError, setCodeError] = useState('');
  const [answer, setAnswer] = useState<ScanMessage | null>(null);
  const [scanning, setScanning] = useState(false);
  const [walkUpOpen, setWalkUpOpen] = useState(false);
  const [tickets, setTickets] = useState<TicketChoice[]>([]);

  useEffect(() => {
    let active = true;
    loadTickets(event.eventId).then(
      found => active && setTickets(found),
      () => active && setTickets([])
    );
    return () => {
      active = false;
    };
  }, [event.eventId, loadTickets]);

  const scan = (submitted: FormEvent) => {
    submitted.preventDefault();
    const ticketCode = code.trim();
    setAnswer(null);
    if (!ticketCode) {
      setCodeError(t('shared.error.validation'));
      return;
    }
    setCodeError('');
    setScanning(true);
    client.eventRegistration
      .scanTicket({ eventId: event.eventId, ticketCode })
      .then(
        result => {
          setScanning(false);
          setCode('');
          setAnswer(scanMessage(result, i18n));
          if (result.outcome === 'Admitted') {
            setCheckedIn(count => count + (result.partySize ?? 1));
          }
        },
        (failed: unknown) => {
          setScanning(false);
          setCodeError(apiErrorMessage(failed, t));
        }
      );
  };

  const registeredWalkUp = (name: string, result: RegistrationResult) => {
    setWalkUpOpen(false);
    const waitlisted = result.status === 'Waitlisted';
    if (!waitlisted) setRegistered(count => count + 1);
    setAnswer({
      tone: 'success',
      text: t(
        waitlisted
          ? 'eventDoor.walkUp.waitlisted'
          : 'eventDoor.walkUp.registered',
        { name }
      ),
    });
  };

  return (
    <Card
      title={event.name}
      icon="check"
      actions={
        <Button
          icon="add"
          label={t('eventDoor.walkUp.open')}
          onClick={() => setWalkUpOpen(true)}
        />
      }
    >
      <p className="pw-muted">
        {formatTimeRange(clock(event.startsAt), clock(event.endsAt))}
      </p>
      <div className="pw-door-counts" aria-live="polite">
        <StatTile
          label={t('eventDoor.count.checkedIn')}
          value={formatNumber(checkedIn)}
          icon="check"
        />
        <StatTile
          label={t('eventDoor.count.registered')}
          value={formatNumber(registered)}
          icon="people"
        />
      </div>
      <form className="pw-door-form" onSubmit={scan} noValidate>
        <TextField
          name="ticketCode"
          label={t('eventDoor.scan.label')}
          hint={t('eventDoor.scan.hint')}
          value={code}
          onChange={setCode}
          maxLength={TICKET_CODE_MAX}
          autoComplete="off"
          required
          error={codeError || undefined}
        />
        <Button
          type="submit"
          variant="go"
          icon="check"
          label={t('eventDoor.scan.go')}
          busy={scanning}
          busyLabel={t('eventDoor.scan.busy')}
        />
      </form>
      <div role="status">
        {answer && <Notice tone={answer.tone}>{answer.text}</Notice>}
      </div>
      <WalkUpDialog
        key={`${event.eventId}:${tickets.length}`}
        client={client}
        eventId={event.eventId}
        open={walkUpOpen}
        onOpenChange={setWalkUpOpen}
        tickets={tickets}
        onRegistered={registeredWalkUp}
      />
    </Card>
  );
}
