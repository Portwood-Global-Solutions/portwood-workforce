import { forwardRef, useState, type FormEvent } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  IncidentOutcome,
  IncidentStatus,
  IncidentView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  CheckboxField,
  DateField,
  Heading,
  Notice,
  SelectField,
  StatusBadge,
  TextAreaField,
} from '@/ui';
import { isoTime } from './reportWizard';
import {
  kindKey,
  notesOf,
  OUTCOMES,
  outcomeKey,
  seesPrivateDetails,
  severityKey,
  severityTone,
  STATUSES,
  statusKey,
  statusTone,
  TEXT_MAX,
} from './incidents';

interface FollowUp {
  note: string;
  status: IncidentStatus;
  outcome: string;
  due: string;
  medical: boolean;
}

function startOf(incident: IncidentView): FollowUp {
  return {
    note: '',
    status: incident.status,
    outcome: incident.outcome ?? '',
    due: incident.followUpDue ?? '',
    medical: incident.neededMedicalCare === true,
  };
}

export interface IncidentDetailProps {
  client: ConsoleClient;
  incident: IncidentView;
  onSaved: (incident: IncidentView) => void;
  onClose: () => void;
}

/**
 * One incident. Everyone who can see it sees what, how serious, and where; the safety
 * officer also sees the private details and records follow-up.
 */
export const IncidentDetail = forwardRef<
  HTMLHeadingElement,
  IncidentDetailProps
>(function IncidentDetail({ client, incident, onSaved, onClose }, heading) {
  const { t, formatDate, formatTime } = useI18n();
  const [form, setForm] = useState<FollowUp>(() => startOf(incident));
  const [outcomeError, setOutcomeError] = useState<string | undefined>();
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(
    null
  );
  const [busy, setBusy] = useState(false);
  const officer = seesPrivateDetails(incident);
  const when = new Date(incident.occurredAt);
  const notes = notesOf(incident.followUpNotes);
  const change = (part: Partial<FollowUp>) =>
    setForm(current => ({ ...current, ...part }));

  const save = async (event: FormEvent) => {
    event.preventDefault();
    setMessage(null);
    if (form.status === 'Closed' && !form.outcome) {
      setOutcomeError(t('incidents.followUp.outcomeRequired'));
      return;
    }
    setOutcomeError(undefined);
    setBusy(true);
    try {
      const saved = await client.incidents.updateIncident({
        followUp: {
          incidentId: incident.incidentId,
          status: form.status,
          followUpNote: form.note.trim() || null,
          followUpDue: form.due || null,
          outcome: (form.outcome || null) as IncidentOutcome | null,
          neededMedicalCare: form.medical,
        },
      });
      onSaved(saved);
      setForm(startOf(saved));
      setMessage({
        ok: true,
        text: t('incidents.followUp.saved', { name: saved.name }),
      });
    } catch (error) {
      setMessage({ ok: false, text: apiErrorMessage(error, t) });
    } finally {
      setBusy(false);
    }
  };

  const facts: [string, string][] = [
    [t('incidents.detail.kind'), t(kindKey(incident.kind))],
    [
      t('incidents.detail.when'),
      `${formatDate(when)} ${formatTime(isoTime(when))}`,
    ],
    [
      t('incidents.detail.where'),
      incident.shiftName ?? incident.eventName ?? t('incidents.detail.nowhere'),
    ],
    [t('incidents.detail.reportedBy'), incident.reportedByName],
  ];
  if (incident.followUpDue) {
    facts.push([t('incidents.detail.due'), formatDate(incident.followUpDue)]);
  }

  return (
    <section
      className="pw-incidents__detail"
      aria-labelledby="pw-incident-detail"
    >
      <Heading level={2} id="pw-incident-detail" ref={heading} tabIndex={-1}>
        {t('incidents.detail.title', { name: incident.name })}
      </Heading>
      <p className="pw-incidents__badges">
        <StatusBadge
          tone={severityTone(incident.severity)}
          label={t(severityKey(incident.severity))}
        />
        <StatusBadge
          tone={statusTone(incident.status)}
          label={t(statusKey(incident.status))}
        />
      </p>
      <dl className="pw-incidents__facts">
        {facts.map(([term, value]) => (
          <div key={term}>
            <dt>{term}</dt>
            <dd>{value}</dd>
          </div>
        ))}
      </dl>
      {officer ? (
        <>
          <Heading level={3}>{t('incidents.detail.private')}</Heading>
          <dl className="pw-incidents__facts">
            <div>
              <dt>{t('incidents.detail.whatHappened')}</dt>
              <dd className="pw-incidents__text">{incident.whatHappened}</dd>
            </div>
            <div>
              <dt>{t('incidents.detail.whatWasDone')}</dt>
              <dd className="pw-incidents__text">
                {incident.whatWasDone ?? t('incidents.detail.nothing')}
              </dd>
            </div>
            <div>
              <dt>{t('incidents.detail.medical')}</dt>
              <dd>
                {incident.neededMedicalCare
                  ? t('incidents.detail.yes')
                  : t('incidents.detail.no')}
              </dd>
            </div>
            {incident.outcome && (
              <div>
                <dt>{t('incidents.detail.outcome')}</dt>
                <dd>{t(outcomeKey(incident.outcome))}</dd>
              </div>
            )}
          </dl>
          <Heading level={3}>{t('incidents.detail.notes')}</Heading>
          {notes.length > 0 ? (
            <ol className="pw-incidents__notes">
              {notes.map(note => (
                <li key={note} className="pw-incidents__text">
                  {note}
                </li>
              ))}
            </ol>
          ) : (
            <p className="pw-muted">{t('incidents.detail.noNotes')}</p>
          )}
        </>
      ) : (
        <Notice tone="info" title={t('incidents.detail.privateHidden')} />
      )}
      {message && (
        <Notice
          tone={message.ok ? 'success' : 'danger'}
          role={message.ok ? 'status' : 'alert'}
        >
          {message.text}
        </Notice>
      )}
      {officer && (
        <form onSubmit={event => void save(event)} noValidate>
          <Heading level={3}>{t('incidents.followUp.title')}</Heading>
          <TextAreaField
            name="followUpNote"
            label={t('incidents.followUp.note')}
            hint={t('incidents.followUp.noteHint')}
            value={form.note}
            onChange={note => change({ note })}
            maxLength={TEXT_MAX}
            rows={3}
          />
          <SelectField
            name="status"
            label={t('incidents.followUp.status')}
            value={form.status}
            onChange={status => change({ status: status as IncidentStatus })}
            options={STATUSES.map(status => ({
              value: status,
              label: t(statusKey(status)),
            }))}
            required
          />
          <SelectField
            name="outcome"
            label={t('incidents.followUp.outcome')}
            hint={t('incidents.followUp.outcomeHint')}
            value={form.outcome}
            onChange={outcome => change({ outcome })}
            options={[
              { value: '', label: t('incidents.followUp.noOutcome') },
              ...OUTCOMES.map(outcome => ({
                value: outcome,
                label: t(outcomeKey(outcome)),
              })),
            ]}
            error={outcomeError}
          />
          <DateField
            name="followUpDue"
            label={t('incidents.followUp.due')}
            value={form.due}
            onChange={due => change({ due })}
          />
          <CheckboxField
            name="neededMedicalCare"
            label={t('incidents.followUp.medical')}
            checked={form.medical}
            onChange={medical => change({ medical })}
          />
          <div className="pw-incidents__actions">
            <Button
              type="submit"
              variant="go"
              icon="check"
              label={t('incidents.followUp.save')}
              busy={busy}
              busyLabel={t('incidents.followUp.saving')}
            />
            <Button
              icon="close"
              label={t('incidents.detail.close')}
              onClick={onClose}
            />
          </div>
        </form>
      )}
      {!officer && (
        <div className="pw-incidents__actions">
          <Button
            icon="close"
            label={t('incidents.detail.close')}
            onClick={onClose}
          />
        </div>
      )}
    </section>
  );
});
