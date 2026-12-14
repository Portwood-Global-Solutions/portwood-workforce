import { useState } from 'react';
import type {
  PlacementView,
  PortalClient,
  TimeEntryView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  DateField,
  Dialog,
  Notice,
  NumberField,
  TextAreaField,
} from '@/ui';
import {
  checkHours,
  errorKey,
  WHAT_MAX,
  type HoursForm,
  type HoursProblems,
} from './myCommitments';

/** The Log hours box: the day, the hours, and what they did, then logMyPlacementHours. */
export function LogHoursDialog({
  client,
  commitment,
  today,
  onClose,
  onLogged,
}: {
  client: PortalClient;
  commitment: PlacementView;
  /** Today as YYYY-MM-DD: the day's default and the latest day allowed. */
  today: string;
  onClose: () => void;
  onLogged: (entry: TimeEntryView) => void;
}) {
  const { t } = useI18n();
  const [form, setForm] = useState<HoursForm>({
    entryDate: today,
    hours: '',
    description: '',
  });
  const [problems, setProblems] = useState<HoursProblems>({});
  const [failed, setFailed] = useState<MessageKey | null>(null);
  const [busy, setBusy] = useState(false);
  const set = (field: keyof HoursForm) => (value: string) =>
    setForm(f => ({ ...f, [field]: value }));
  const problem = (field: keyof HoursForm) => {
    const key = problems[field];
    return key ? t(key) : undefined;
  };

  const send = async () => {
    const found = checkHours(form, today);
    setProblems(found);
    setFailed(null);
    if (Object.keys(found).length) return;
    setBusy(true);
    try {
      onLogged(
        await client.placements.logMyPlacementHours({
          entry: {
            placementId: commitment.placementId,
            entryDate: form.entryDate,
            hours: Number(form.hours),
            description: form.description.trim(),
          },
        })
      );
    } catch (error) {
      setFailed(errorKey(error));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open
      onOpenChange={open => !open && onClose()}
      title={t('myCommitments.form.title', { role: commitment.roleName })}
      description={t('myCommitments.form.description')}
      actions={
        <Button
          variant="go"
          icon="clock"
          label={t('myCommitments.form.go')}
          busy={busy}
          busyLabel={t('myCommitments.form.busy')}
          onClick={send}
        />
      }
    >
      <div className="pw-my-commitments__form">
        {failed && <Notice tone="danger" role="alert" title={t(failed)} />}
        <DateField
          name="entryDate"
          label={t('myCommitments.form.date')}
          required
          value={form.entryDate}
          max={today}
          error={problem('entryDate')}
          onChange={set('entryDate')}
        />
        <NumberField
          name="hours"
          label={t('myCommitments.form.hours')}
          required
          decimals
          value={form.hours}
          error={problem('hours')}
          onChange={set('hours')}
        />
        <TextAreaField
          name="description"
          label={t('myCommitments.form.what')}
          required
          maxLength={WHAT_MAX}
          rows={3}
          value={form.description}
          error={problem('description')}
          onChange={set('description')}
        />
      </div>
    </Dialog>
  );
}
