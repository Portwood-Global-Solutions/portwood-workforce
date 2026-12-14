import { useState } from 'react';
import type {
  ConsoleClient,
  PlacementEndReason,
  PlacementView,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, DateField, Dialog, Notice, SelectField } from '@/ui';
import { placementsErrorKey } from './placementWizard';

/** Each end reason, with its plain words. */
export const END_REASONS: { value: PlacementEndReason; key: MessageKey }[] = [
  { value: 'Term Complete', key: 'placements.reason.termComplete' },
  { value: 'Moved Away', key: 'placements.reason.movedAway' },
  { value: 'Schedule Changed', key: 'placements.reason.scheduleChanged' },
  { value: 'Personal Reasons', key: 'placements.reason.personal' },
  { value: 'Not a Good Fit', key: 'placements.reason.notAFit' },
  { value: 'Other', key: 'placements.reason.other' },
];

interface Problems {
  endDate?: MessageKey;
  reason?: MessageKey;
}

/**
 * The End box: the last day and why, then Placements.endPlacement. Term
 * Complete marks the placement Completed; any other reason marks it Ended.
 */
export function EndDialog({
  client,
  placement,
  today,
  onClose,
  onEnded,
}: {
  client: ConsoleClient;
  placement: PlacementView;
  /** Today as YYYY-MM-DD: the last day's default, unless it starts later. */
  today: string;
  onClose: () => void;
  onEnded: (ended: PlacementView) => void;
}) {
  const { t } = useI18n();
  const [endDate, setEndDate] = useState(
    placement.startDate > today ? placement.startDate : today
  );
  const [reason, setReason] = useState('');
  const [problems, setProblems] = useState<Problems>({});
  const [failed, setFailed] = useState<MessageKey | null>(null);
  const [busy, setBusy] = useState(false);

  const end = async () => {
    const found: Problems = {
      endDate: endDate ? undefined : 'placements.end.needDate',
      reason: reason ? undefined : 'placements.end.needReason',
    };
    setProblems(found);
    setFailed(null);
    if (found.endDate || found.reason) return;
    setBusy(true);
    try {
      onEnded(
        await client.placements.endPlacement({
          placementId: placement.placementId,
          endDate,
          reason: reason as PlacementEndReason,
        })
      );
    } catch (error) {
      setFailed(placementsErrorKey(error));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open
      onOpenChange={open => !open && onClose()}
      title={t('placements.end.title', { name: placement.contactName })}
      description={t('placements.end.description')}
      actions={
        <Button
          variant="go"
          icon="check"
          label={t('placements.end.go')}
          busy={busy}
          busyLabel={t('placements.end.busy')}
          onClick={end}
        />
      }
    >
      <div className="pw-placements-end">
        {failed && <Notice tone="danger" role="alert" title={t(failed)} />}
        <DateField
          name="endDate"
          label={t('placements.end.date')}
          required
          value={endDate}
          min={placement.startDate}
          error={problems.endDate && t(problems.endDate)}
          onChange={setEndDate}
        />
        <SelectField
          name="reason"
          label={t('placements.end.reason')}
          required
          value={reason}
          error={problems.reason && t(problems.reason)}
          options={[
            { value: '', label: t('placements.end.pick') },
            ...END_REASONS.map(r => ({ value: r.value, label: t(r.key) })),
          ]}
          onChange={setReason}
        />
      </div>
    </Dialog>
  );
}
