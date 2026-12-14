import { useCallback, useEffect, useMemo, useState } from 'react';
import { useSearchParams } from 'react-router';
import type {
  AssignmentView,
  ConsoleClient,
  RosterActionType,
  WalkInResult,
} from '@/api/generated';
import { apiErrorMessage } from '@/api/ApiProvider';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  DateField,
  HowItWorks,
  Notice,
  Page,
  SelectField,
  type StatusTone,
} from '@/ui';
import { useWizardAdapters, Wizard, type WizardDraft } from '@/wizard';
import { createCloseOutWizard } from './closeOutWizard';
import { localDay, localTime, rosterCounts, rowErrorKey } from './dayOfRoster';
import { RosterSummary } from './RosterSummary';
import { RosterTable } from './RosterTable';
import { useRoster, useShifts } from './useDayData';
import { WalkInDialog } from './WalkInDialog';
import './dayOfRoster.css';

interface Message {
  tone: StatusTone;
  text: string;
}

interface CloseOut {
  draft: WizardDraft | null;
  /** Remounts the wizard after a failed Publish, with the answers kept. */
  attempt: number;
  error: string | null;
}

/** Today (#/today): pick a shift, check people in and out, add walk-ins, close out. */
export function DayOfRosterScreen({ client }: { client: ConsoleClient }) {
  const { t, formatDate, formatTimeRange } = useI18n();
  const drafts = useWizardAdapters().drafts;
  const [params, setParams] = useSearchParams();
  const draftId = params.get('draft');
  const [day, setDay] = useState(localDay);
  const shifts = useShifts(client, day);
  const wanted = params.get('shift') ?? '';
  const shift =
    shifts.data.find(s => s.shiftId === wanted) ?? shifts.data[0] ?? null;
  const shiftId = shift?.shiftId ?? '';
  const roster = useRoster(client, shiftId);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
  const [walkInOpen, setWalkInOpen] = useState(false);
  const [closeOut, setCloseOut] = useState<CloseOut | null>(null);

  // Home opens a saved close-out here as ?draft=<id>: go to its day and shift.
  useEffect(() => {
    if (!draftId) return;
    let active = true;
    drafts.loadDraft(draftId).then(
      draft => {
        if (!active || !draft) return;
        const { day: savedDay, shiftId: savedShift } = draft.answers;
        if (typeof savedDay === 'string') setDay(savedDay);
        if (typeof savedShift === 'string') {
          setParams({ shift: savedShift }, { replace: true });
        }
        setCloseOut({ draft, attempt: 0, error: null });
      },
      () => undefined
    );
    return () => {
      active = false;
    };
  }, [draftId, drafts, setParams]);

  const pickShift = (next: string) => {
    setMessage(null);
    setParams({ shift: next }, { replace: true });
  };

  const act = async (row: AssignmentView, action: RosterActionType) => {
    setBusyId(row.assignmentId);
    setMessage(null);
    try {
      const [result] = await client.hours.applyRosterActions({
        actions: [
          {
            assignmentId: row.assignmentId,
            action,
            at: new Date().toISOString(),
          },
        ],
      });
      if (result?.errorKey) {
        setMessage({
          tone: 'danger',
          text: t(rowErrorKey(result.errorKey, 'Hours.applyRosterActions')),
        });
      } else if (result) {
        roster.apply(result);
        setMessage({
          tone: 'success',
          text: t('dayOfRoster.action.done', { name: row.contactName }),
        });
      }
    } catch (error) {
      setMessage({ tone: 'danger', text: apiErrorMessage(error, t) });
    } finally {
      setBusyId(null);
    }
  };

  const walkInAdded = (result: WalkInResult, name: string) => {
    const found = result.matchedExisting
      ? t('dayOfRoster.walkIn.found', { name })
      : t('dayOfRoster.walkIn.added', { name });
    const text = result.waiverNeeded
      ? `${found} ${t('dayOfRoster.walkIn.waiver')}`
      : found;
    setMessage({ tone: result.waiverNeeded ? 'warning' : 'success', text });
    roster.reload();
  };

  const onError = useCallback(
    (error: unknown) =>
      setCloseOut(current => ({
        draft: current?.draft ?? null,
        attempt: (current?.attempt ?? 0) + 1,
        error: apiErrorMessage(error, t),
      })),
    [t]
  );
  const reloadRoster = roster.reload;
  const reloadShifts = shifts.reload;
  const backToRoster = useCallback(() => {
    setCloseOut(null);
    setParams(shiftId ? { shift: shiftId } : {}, { replace: true });
    reloadRoster();
    reloadShifts();
  }, [reloadRoster, reloadShifts, setParams, shiftId]);

  const rows = roster.data;
  const definition = useMemo(
    () =>
      shift
        ? createCloseOutWizard({
            client,
            shift,
            day,
            rows,
            onError,
            onBack: backToRoster,
          })
        : null,
    [client, shift, day, rows, onError, backToRoster]
  );

  if (closeOut && definition && roster.state === 'ready') {
    return (
      <Page title={t('dayOfRoster.closeOut.title')} width="measure">
        <div role="alert">
          {closeOut.error && (
            <Notice tone="danger" title={t('dayOfRoster.closeOut.failed')}>
              {closeOut.error}
            </Notice>
          )}
        </div>
        <Wizard
          key={closeOut.attempt}
          definition={definition}
          initialDraft={closeOut.draft}
          onExit={() => {
            setMessage({
              tone: 'success',
              text: t('dayOfRoster.closeOut.stopped'),
            });
            backToRoster();
          }}
        />
      </Page>
    );
  }

  const shiftOptions = shifts.data.map(s => ({
    value: s.shiftId,
    label: t('dayOfRoster.shift.option', {
      role: s.roleName,
      time: formatTimeRange(localTime(s.startsAt), localTime(s.endsAt)),
    }),
  }));

  return (
    <Page
      title={t('dayOfRoster.title')}
      eyebrow={formatDate(day, 'full')}
      icon="clock"
      intro={t('dayOfRoster.intro')}
      actions={
        shift && (
          <>
            <Button
              icon="add"
              label={t('dayOfRoster.walkIn.open')}
              onClick={() => setWalkInOpen(true)}
            />
            <Button
              variant="go"
              icon="check"
              label={t('dayOfRoster.closeOut.open')}
              onClick={() =>
                setCloseOut({ draft: null, attempt: 0, error: null })
              }
            />
          </>
        )
      }
    >
      <HowItWorks
        title={t('dayOfRoster.guide.title')}
        steps={[
          t('dayOfRoster.guide.pick'),
          t('dayOfRoster.guide.checkIn'),
          t('dayOfRoster.guide.closeOut'),
        ]}
      />
      <div className="pw-roster__top">
        <div className="pw-roster__pickers">
          <DateField
            name="day"
            label={t('dayOfRoster.day.label')}
            required
            value={day}
            onChange={next => {
              if (!next) return;
              setDay(next);
              setParams({}, { replace: true });
            }}
          />
          {shiftOptions.length > 0 && (
            <SelectField
              name="shift"
              label={t('dayOfRoster.shift.label')}
              required
              value={shiftId}
              onChange={pickShift}
              options={shiftOptions}
            />
          )}
        </div>
        {shift && roster.state === 'ready' && rows.length > 0 && (
          <RosterSummary counts={rosterCounts(rows)} />
        )}
      </div>
      {shifts.state === 'error' && (
        <Notice tone="danger" title={t('dayOfRoster.shift.loadFailed')} />
      )}
      {shifts.state === 'ready' && !shift && (
        <div className="pw-roster__none">
          <Notice tone="info" title={t('dayOfRoster.shift.none')}>
            {t('dayOfRoster.shift.noneNext')}
          </Notice>
          <ButtonLink
            to="/calendar"
            icon="calendar"
            label={t('dayOfRoster.shift.openCalendar')}
          />
        </div>
      )}
      {/* The live regions stay in the page so messages are read aloud, but
          take no room until a message arrives (see dayOfRoster.css). */}
      <div className="pw-roster__live">
        <div role="alert">
          {message?.tone === 'danger' && (
            <Notice tone="danger" title={message.text} />
          )}
        </div>
        <div role="status">
          {message && message.tone !== 'danger' && (
            <Notice tone={message.tone} title={message.text} />
          )}
        </div>
      </div>
      {shift && (
        <RosterTable
          key={shiftId}
          rows={rows}
          state={roster.state}
          busyId={busyId}
          onAction={act}
          onRetry={roster.reload}
          emptyAction={
            <Button
              icon="add"
              label={t('dayOfRoster.walkIn.open')}
              onClick={() => setWalkInOpen(true)}
            />
          }
        />
      )}
      {shift && (
        <WalkInDialog
          client={client}
          shiftId={shiftId}
          open={walkInOpen}
          onOpenChange={setWalkInOpen}
          onAdded={walkInAdded}
        />
      )}
    </Page>
  );
}
