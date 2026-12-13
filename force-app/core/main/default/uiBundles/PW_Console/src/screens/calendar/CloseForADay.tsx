import { useEffect, useState } from 'react';
import {
  PwApiError,
  type ConsoleClient,
  type LocationSummary,
  type ShiftView,
} from '@/api/generated';
import { toIsoDate, useI18n } from '@/i18n';
import {
  Button,
  DateField,
  LinkButton,
  Notice,
  SelectField,
  TextAreaField,
} from '@/ui';
import { ActionDialog, useAction, type DialogDone } from './ShiftDialogs';

/** The places a day can be closed at: active ones, by name. */
export function openPlaces(found: LocationSummary[]): LocationSummary[] {
  return found
    .filter(place => place.active)
    .sort((a, b) =>
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
    );
}

/** What closing the day would call off: shifts not yet cancelled, and the people on them. */
export function closingCount(shifts: ShiftView[]): {
  shifts: number;
  people: number;
} {
  const open = shifts.filter(shift => shift.status !== 'Cancelled');
  return {
    shifts: open.length,
    people: open.reduce((sum, shift) => sum + shift.filled, 0),
  };
}

type Stage =
  { kind: 'answers' } | { kind: 'confirm'; shifts: number; people: number };

/**
 * Close for a day (SHF-011): pick a place and a day, say why, see what will
 * be called off, and say yes once. cancelLocationDay does the rest.
 */
export function CloseForADayDialog(props: {
  client: ConsoleClient;
  /** The day the box starts on. */
  day: Date;
  onClose: () => void;
  onDone: DialogDone;
}) {
  const { t, formatDate } = useI18n();
  const action = useAction();
  const [places, setPlaces] = useState<LocationSummary[] | null>(null);
  const [locationId, setLocationId] = useState('');
  const [day, setDay] = useState(() => toIsoDate(props.day));
  const [reason, setReason] = useState('');
  const [errors, setErrors] = useState<{
    place?: boolean;
    day?: boolean;
    reason?: boolean;
  }>({});
  const [stage, setStage] = useState<Stage>({ kind: 'answers' });

  useEffect(() => {
    let active = true;
    props.client.shiftGeneration.listLocations({}).then(
      found => {
        if (!active) return;
        const open = openPlaces(found);
        setPlaces(open);
        if (open.length === 1) setLocationId(open[0]!.locationId);
      },
      () => active && setPlaces([])
    );
    return () => {
      active = false;
    };
  }, [props.client]);

  const placeName = places?.find(p => p.locationId === locationId)?.name ?? '';
  const dayWords = day ? formatDate(day, 'full') : '';
  const required = t('calendar.field.required');
  const blankReason = t('shared.error.validation');

  // The blue button: check the answers, count what the day holds, and ask.
  function check() {
    const found = {
      place: !locationId,
      day: !day,
      reason: !reason.trim(),
    };
    setErrors(found);
    if (found.place || found.day || found.reason) return;
    void action.run(async () => {
      const shifts = await props.client.shiftGeneration.listCalendar({
        query: {
          range: { startDate: day, endDate: day },
          programIds: [],
          locationIds: [locationId],
        },
      });
      setStage({ kind: 'confirm', ...closingCount(shifts) });
    });
  }

  function close() {
    void action.run(async () => {
      try {
        const outcome = await props.client.shiftGeneration.cancelLocationDay({
          request: { locationId, day, reason: reason.trim() },
        });
        props.onDone(
          t('calendar.closeDay.done', {
            place: placeName,
            day: dayWords,
            shifts: outcome.shiftsCancelled,
            events: outcome.eventsCancelled,
            people: outcome.peopleNotified + outcome.attendeesNotified,
          })
        );
      } catch (error) {
        // A refused reason goes back next to the box; other refusals show above it.
        if (
          error instanceof PwApiError &&
          error.labelKey === 'PW_Error_Validation'
        ) {
          setErrors({ reason: true });
          setStage({ kind: 'answers' });
          return;
        }
        throw error;
      }
    });
  }

  const save =
    stage.kind === 'answers' ? (
      <Button
        variant="go"
        icon="next"
        label={t('calendar.closeDay.save')}
        busy={action.busy}
        busyLabel={t('calendar.closeDay.checking')}
        onClick={check}
      />
    ) : (
      <>
        <LinkButton
          icon="back"
          action="back"
          label={t('calendar.closeDay.back')}
          onClick={() => setStage({ kind: 'answers' })}
        />
        <Button
          variant="stop"
          icon="stop"
          label={t('calendar.closeDay.yes')}
          busy={action.busy}
          onClick={close}
        />
      </>
    );

  return (
    <ActionDialog
      title={t('calendar.closeDay.title')}
      description={t('calendar.closeDay.hint')}
      failure={action.failure}
      onClose={props.onClose}
      save={save}
    >
      {stage.kind === 'confirm' ? (
        <Notice tone="warning" role="status">
          <p>
            {t('calendar.closeDay.confirm', {
              place: placeName,
              day: dayWords,
              shifts: stage.shifts,
              people: stage.people,
            })}
          </p>
        </Notice>
      ) : (
        <>
          {places !== null && places.length === 0 && (
            <Notice tone="info">
              <p>{t('calendar.closeDay.noPlaces')}</p>
            </Notice>
          )}
          <SelectField
            name="locationId"
            label={t('calendar.closeDay.place')}
            required
            value={locationId}
            options={(places ?? []).map(place => ({
              value: place.locationId,
              label: place.name,
            }))}
            error={errors.place ? required : undefined}
            onChange={setLocationId}
          />
          <DateField
            name="day"
            label={t('calendar.closeDay.day')}
            required
            value={day}
            error={errors.day ? required : undefined}
            onChange={setDay}
          />
          <TextAreaField
            name="reason"
            label={t('calendar.closeDay.reason')}
            hint={t('calendar.closeDay.reasonHint')}
            required
            maxLength={1000}
            rows={3}
            value={reason}
            error={errors.reason ? blankReason : undefined}
            onChange={setReason}
          />
        </>
      )}
    </ActionDialog>
  );
}
