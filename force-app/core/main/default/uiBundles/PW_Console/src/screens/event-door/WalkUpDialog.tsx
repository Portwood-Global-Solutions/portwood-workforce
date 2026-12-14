import { useState, type FormEvent } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type { ConsoleClient, RegistrationResult } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Dialog, Notice, SelectField, TextField } from '@/ui';
import {
  missingWalkUpAnswers,
  walkUpRequest,
  type TicketChoice,
  type WalkUpAnswers,
  type WalkUpField,
} from './eventDoor';

const FORM_ID = 'pw-event-door-walk-up';
const BLANK: WalkUpAnswers = {
  firstName: '',
  lastName: '',
  email: '',
  ticketTypeId: '',
};

export interface WalkUpDialogProps {
  client: ConsoleClient;
  eventId: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** The event's tickets. Empty: the box says walk-ups can't be added here yet. */
  tickets: TicketChoice[];
  /** Called once the walk-up is signed up, with their name and the answer. */
  onRegistered: (name: string, result: RegistrationResult) => void;
}

/** Add walk-up: signs up one person who came without a ticket (registerWalkUp). */
export function WalkUpDialog({
  client,
  eventId,
  open,
  onOpenChange,
  tickets,
  onRegistered,
}: WalkUpDialogProps) {
  const { t } = useI18n();
  const [answers, setAnswers] = useState<WalkUpAnswers>(() => ({
    ...BLANK,
    ticketTypeId: tickets.length === 1 ? (tickets[0]?.ticketTypeId ?? '') : '',
  }));
  const [missing, setMissing] = useState<WalkUpField[]>([]);
  const [failure, setFailure] = useState('');
  const [busy, setBusy] = useState(false);

  const set = (field: WalkUpField) => (value: string) =>
    setAnswers(current => ({ ...current, [field]: value }));
  const error = (field: WalkUpField) =>
    missing.includes(field) ? t('eventDoor.walkUp.required') : undefined;

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const blank = missingWalkUpAnswers(answers);
    setMissing(blank);
    setFailure('');
    if (blank.length > 0) return;
    setBusy(true);
    client.eventRegistration
      .registerWalkUp({ request: walkUpRequest(eventId, answers) })
      .then(
        result => {
          setBusy(false);
          setAnswers(BLANK);
          onRegistered(
            `${answers.firstName.trim()} ${answers.lastName.trim()}`,
            result
          );
        },
        (failed: unknown) => {
          setBusy(false);
          setFailure(apiErrorMessage(failed, t));
        }
      );
  };

  const actions = tickets.length > 0 && (
    <Button
      type="submit"
      form={FORM_ID}
      variant="go"
      icon="add"
      label={t('eventDoor.walkUp.go')}
      busy={busy}
      busyLabel={t('eventDoor.walkUp.busy')}
    />
  );

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title={t('eventDoor.walkUp.title')}
      description={t('eventDoor.walkUp.description')}
      actions={actions}
    >
      {tickets.length === 0 ? (
        <Notice tone="info">{t('eventDoor.walkUp.noTickets')}</Notice>
      ) : (
        <form
          id={FORM_ID}
          className="pw-door-form"
          onSubmit={submit}
          noValidate
        >
          {failure && (
            <Notice tone="danger" role="alert">
              {failure}
            </Notice>
          )}
          <TextField
            name="firstName"
            label={t('eventDoor.walkUp.firstName')}
            value={answers.firstName}
            onChange={set('firstName')}
            maxLength={40}
            autoComplete="off"
            required
            error={error('firstName')}
          />
          <TextField
            name="lastName"
            label={t('eventDoor.walkUp.lastName')}
            value={answers.lastName}
            onChange={set('lastName')}
            maxLength={80}
            autoComplete="off"
            required
            error={error('lastName')}
          />
          <TextField
            name="email"
            type="email"
            label={t('eventDoor.walkUp.email')}
            hint={t('eventDoor.walkUp.emailHint')}
            value={answers.email}
            onChange={set('email')}
            maxLength={80}
            autoComplete="off"
          />
          <SelectField
            name="ticketTypeId"
            label={t('eventDoor.walkUp.ticket')}
            value={answers.ticketTypeId}
            onChange={set('ticketTypeId')}
            options={tickets.map(ticket => ({
              value: ticket.ticketTypeId,
              label: ticket.name,
            }))}
            required
            error={error('ticketTypeId')}
          />
        </form>
      )}
    </Dialog>
  );
}
