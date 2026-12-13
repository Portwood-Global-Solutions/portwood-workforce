import { useEffect, useState, type ReactNode } from 'react';
import type { ConsoleClient, ShiftView } from '@/api/generated';
import { toIsoDate, useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  CheckboxField,
  DateField,
  Dialog,
  Notice,
  NumberField,
  SelectField,
  TextAreaField,
  TimeField,
  type SelectOption,
} from '@/ui';
import {
  clock,
  errorKey,
  minutesBetween,
  toDateTime,
  wholeNumber,
} from './calendarWeek';

/** What a dialog tells the Calendar when its action worked: words for the page. */
export type DialogDone = (message: string) => void;

type Errors = Record<string, MessageKey | undefined>;

/** Runs one service call: blocks double clicks and keeps the plain error for the dialog. */
function useAction() {
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<MessageKey | null>(null);
  async function run(call: () => Promise<void>) {
    if (busy) return;
    setBusy(true);
    setFailure(null);
    try {
      await call();
    } catch (error) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  }
  return { busy, failure, setFailure, run };
}

function ActionDialog({
  title,
  description,
  failure,
  save,
  onClose,
  children,
}: {
  title: string;
  description?: string;
  failure: MessageKey | null;
  save: ReactNode;
  onClose: () => void;
  children: ReactNode;
}) {
  const { t } = useI18n();
  return (
    <Dialog
      open
      onOpenChange={open => !open && onClose()}
      title={title}
      description={description}
      actions={save}
    >
      {failure && (
        <Notice tone="danger" role="alert">
          <p>{t(failure)}</p>
        </Notice>
      )}
      {children}
    </Dialog>
  );
}

/** Checks start, end, and spots; the same words the service uses for a shift that ends first. */
function checkTimes(start: string, end: string, spots: string): Errors {
  const errors: Errors = {};
  if (!start) errors.start = 'calendar.field.required';
  if (!end) errors.end = 'calendar.field.required';
  if (start && end && minutesBetween(start, end) <= 0) {
    errors.end = 'shiftGeneration.error.endsBeforeStart';
  }
  if (wholeNumber(spots) === null) errors.spots = 'calendar.field.spotsInvalid';
  return errors;
}

function TimesAndSpots(props: {
  start: string;
  end: string;
  spots: string;
  errors: Errors;
  onChange: (name: 'start' | 'end' | 'spots', value: string) => void;
}) {
  const { t } = useI18n();
  const err = (name: string) => {
    const key = props.errors[name];
    return key ? t(key) : undefined;
  };
  return (
    <>
      <TimeField
        name="start"
        label={t('calendar.field.start')}
        required
        value={props.start}
        error={err('start')}
        onChange={v => props.onChange('start', v)}
      />
      <TimeField
        name="end"
        label={t('calendar.field.end')}
        required
        value={props.end}
        error={err('end')}
        onChange={v => props.onChange('end', v)}
      />
      <NumberField
        name="spots"
        label={t('calendar.field.spots')}
        required
        value={props.spots}
        error={err('spots')}
        onChange={v => props.onChange('spots', v)}
      />
    </>
  );
}

/** Add one shift by hand (createShift). Roles come from the programs (ProgramView.roles). */
export function AddShiftDialog(props: {
  client: ConsoleClient;
  day: Date;
  onClose: () => void;
  onDone: DialogDone;
}) {
  const { t } = useI18n();
  const action = useAction();
  const [roles, setRoles] = useState<SelectOption[] | null>(null);
  const [form, setForm] = useState({
    role: '',
    day: toIsoDate(props.day),
    start: '09:00',
    end: '12:00',
    spots: '6',
  });
  const [errors, setErrors] = useState<Errors>({});
  const { client } = props;
  const { setFailure } = action;

  useEffect(() => {
    client.shiftGeneration
      .listPrograms({})
      .then(programs =>
        setRoles(
          programs.flatMap(program =>
            program.roles.map(role => ({
              value: role.roleId,
              label: t('calendar.add.roleOption', {
                program: program.name,
                role: role.name,
              }),
            }))
          )
        )
      )
      .catch((error: unknown) => {
        setRoles([]);
        setFailure(errorKey(error));
      });
  }, [client, t, setFailure]);

  function save() {
    const found = checkTimes(form.start, form.end, form.spots);
    if (!form.role) found.role = 'calendar.field.required';
    if (!form.day) found.day = 'calendar.field.required';
    setErrors(found);
    if (Object.values(found).some(Boolean)) return;
    void action.run(async () => {
      await client.shiftGeneration.createShift({
        draft: {
          roleId: form.role,
          startsAt: toDateTime(form.day, form.start),
          endsAt: toDateTime(form.day, form.end),
          capacity: wholeNumber(form.spots) ?? 1,
          visibility: 'Same as Role',
        },
      });
      props.onDone(t('calendar.edit.saved'));
    });
  }

  const set = (name: keyof typeof form, value: string) =>
    setForm(current => ({ ...current, [name]: value }));
  return (
    <ActionDialog
      title={t('calendar.add.title')}
      failure={action.failure}
      onClose={props.onClose}
      save={
        <Button
          variant="go"
          icon="add"
          label={t('calendar.add.save')}
          busy={action.busy}
          disabled={roles?.length === 0}
          onClick={save}
        />
      }
    >
      {roles?.length === 0 && !action.failure && (
        <Notice tone="info">
          <p>{t('calendar.add.noRoles')}</p>
          <ButtonLink
            to="/programs/new"
            icon="add"
            label={t('calendar.add.noRoles.action')}
          />
        </Notice>
      )}
      <SelectField
        name="role"
        label={t('calendar.add.role')}
        required
        options={roles ?? []}
        value={form.role}
        error={errors.role && t(errors.role)}
        onChange={v => set('role', v)}
      />
      <DateField
        name="day"
        label={t('calendar.add.day')}
        required
        value={form.day}
        error={errors.day && t(errors.day)}
        onChange={v => set('day', v)}
      />
      <TimesAndSpots {...form} errors={errors} onChange={set} />
    </ActionDialog>
  );
}

/** Change one shift's time and spots (updateShifts). Only what changed is sent. */
export function EditShiftDialog(props: {
  client: ConsoleClient;
  shift: ShiftView;
  onClose: () => void;
  onDone: DialogDone;
}) {
  const { t } = useI18n();
  const { shift } = props;
  const action = useAction();
  const was = { start: clock(shift.startsAt), end: clock(shift.endsAt) };
  const [form, setForm] = useState({
    ...was,
    spots: String(shift.capacity),
  });
  const [errors, setErrors] = useState<Errors>({});

  function save() {
    const found = checkTimes(form.start, form.end, form.spots);
    setErrors(found);
    if (Object.values(found).some(Boolean)) return;
    const move = minutesBetween(was.start, form.start);
    const duration = minutesBetween(form.start, form.end);
    const capacity = wholeNumber(form.spots);
    void action.run(async () => {
      await props.client.shiftGeneration.updateShifts({
        change: {
          shiftIds: [shift.shiftId],
          moveMinutes: move === 0 ? null : move,
          newDurationMinutes:
            duration === minutesBetween(was.start, was.end) ? null : duration,
          capacity: capacity === shift.capacity ? null : capacity,
        },
      });
      props.onDone(t('calendar.edit.saved'));
    });
  }

  return (
    <ActionDialog
      title={t('calendar.edit.title', { shift: shift.roleName })}
      description={t('calendar.edit.hint')}
      failure={action.failure}
      onClose={props.onClose}
      save={
        <Button
          variant="go"
          icon="check"
          label={t('calendar.edit.save')}
          busy={action.busy}
          onClick={save}
        />
      }
    >
      <TimesAndSpots
        {...form}
        errors={errors}
        onChange={(name, value) =>
          setForm(current => ({ ...current, [name]: value }))
        }
      />
    </ActionDialog>
  );
}

/** Copy the picked shifts some weeks ahead (copyShifts). */
export function CopyShiftsDialog(props: {
  client: ConsoleClient;
  shiftIds: string[];
  onClose: () => void;
  onDone: DialogDone;
}) {
  const i18n = useI18n();
  const { t } = i18n;
  const action = useAction();
  const [weeks, setWeeks] = useState('1');
  const [invalid, setInvalid] = useState(false);

  function save() {
    const count = wholeNumber(weeks);
    setInvalid(count === null);
    if (count === null) return;
    void action.run(async () => {
      const made = await props.client.shiftGeneration.copyShifts({
        request: {
          sourceShiftIds: props.shiftIds,
          offsetDays: count * 7,
          copies: 1,
        },
      });
      props.onDone(i18n.plural('calendar.copy.done', made.length));
    });
  }

  return (
    <ActionDialog
      title={t('calendar.copy.title')}
      description={i18n.plural('calendar.picked', props.shiftIds.length)}
      failure={action.failure}
      onClose={props.onClose}
      save={
        <Button
          variant="go"
          icon="share"
          label={t('calendar.copy.save')}
          busy={action.busy}
          onClick={save}
        />
      }
    >
      <NumberField
        name="weeks"
        label={t('calendar.copy.weeks')}
        hint={t('calendar.copy.weeksHint')}
        required
        value={weeks}
        error={invalid ? t('calendar.field.spotsInvalid') : undefined}
        onChange={setWeeks}
      />
    </ActionDialog>
  );
}

/** Cancel the picked shifts and tell the people on them (cancelShifts). */
export function CancelShiftsDialog(props: {
  client: ConsoleClient;
  shiftIds: string[];
  onClose: () => void;
  onDone: DialogDone;
}) {
  const { t } = useI18n();
  const action = useAction();
  const [reason, setReason] = useState('');
  const [offer, setOffer] = useState(true);
  const [invalid, setInvalid] = useState(false);

  function save() {
    const text = reason.trim();
    setInvalid(!text);
    if (!text) return;
    void action.run(async () => {
      const outcome = await props.client.shiftGeneration.cancelShifts({
        request: {
          shiftIds: props.shiftIds,
          reason: text,
          offerAlternatives: offer,
        },
      });
      props.onDone(
        t('calendar.cancel.done', {
          shifts: outcome.shiftsCancelled,
          people: outcome.peopleNotified,
        })
      );
    });
  }

  return (
    <ActionDialog
      title={t('calendar.cancel.title')}
      description={t('calendar.cancel.hint')}
      failure={action.failure}
      onClose={props.onClose}
      save={
        <Button
          variant="stop"
          icon="stop"
          label={t('calendar.cancel.save')}
          busy={action.busy}
          onClick={save}
        />
      }
    >
      <TextAreaField
        name="reason"
        label={t('calendar.cancel.reason')}
        required
        maxLength={1000}
        value={reason}
        error={invalid ? t('calendar.field.required') : undefined}
        onChange={setReason}
      />
      <CheckboxField
        name="offer"
        label={t('calendar.cancel.offer')}
        checked={offer}
        onChange={setOffer}
      />
    </ActionDialog>
  );
}
