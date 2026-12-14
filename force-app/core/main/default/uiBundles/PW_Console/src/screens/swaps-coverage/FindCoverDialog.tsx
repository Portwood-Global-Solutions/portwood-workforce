import { useState, type FormEvent } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { CoverageView } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Dialog, Notice, NumberField, TextAreaField } from '@/ui';

/** The reason holds at most 1000 characters (CoverageRequestInput.reason). */
const REASON_MAX = 1000;

export interface CoverTarget {
  shiftId: string;
  /** Left out when the shift came from a link and its name is not known here. */
  shiftName?: string;
}

export interface FindCoverDialogProps {
  target: CoverTarget | null;
  onClose: () => void;
  onSent: (coverage: CoverageView) => void;
}

/** Asks how many people a shift needs, then sends the first wave through Swaps.requestCoverage. */
export function FindCoverDialog({
  target,
  onClose,
  onSent,
}: FindCoverDialogProps) {
  const { t } = useI18n();
  const client = useConsoleClient();
  const [spots, setSpots] = useState('1');
  const [reason, setReason] = useState('');
  const [spotsError, setSpotsError] = useState<string | undefined>();
  const [failure, setFailure] = useState<string | undefined>();
  const [busy, setBusy] = useState(false);

  const reset = () => {
    setSpots('1');
    setReason('');
    setSpotsError(undefined);
    setFailure(undefined);
  };

  const close = (open: boolean) => {
    if (open || busy) return;
    reset();
    onClose();
  };

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    if (!target) return;
    const spotsNeeded = Number(spots.trim());
    if (!Number.isInteger(spotsNeeded) || spotsNeeded < 1) {
      setSpotsError(t('shared.error.validation'));
      return;
    }
    setBusy(true);
    setFailure(undefined);
    try {
      const coverage = await client.swaps.requestCoverage({
        request: {
          shiftId: target.shiftId,
          spotsNeeded,
          reason: reason.trim() || null,
        },
      });
      reset();
      onSent(coverage);
    } catch (error: unknown) {
      setFailure(apiErrorMessage(error, t));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={target !== null}
      onOpenChange={close}
      title={
        target?.shiftName
          ? t('swaps.coverage.findCoverFor', { shift: target.shiftName })
          : t('swaps.coverage.findCover')
      }
      description={t('swaps.coverage.findCoverHint')}
      actions={
        <Button
          type="submit"
          form="pw-find-cover"
          variant="go"
          icon="people"
          label={t('swaps.coverage.send')}
          busy={busy}
          busyLabel={t('swaps.coverage.saving')}
        />
      }
    >
      <form id="pw-find-cover" noValidate onSubmit={submit}>
        {failure && (
          <Notice tone="danger" role="alert">
            {failure}
          </Notice>
        )}
        <NumberField
          name="spotsNeeded"
          label={t('swaps.coverage.spots')}
          hint={t('swaps.coverage.spotsHint')}
          value={spots}
          onChange={value => {
            setSpots(value);
            setSpotsError(undefined);
          }}
          required
          error={spotsError}
        />
        <TextAreaField
          name="reason"
          label={t('swaps.coverage.reason')}
          value={reason}
          onChange={setReason}
          maxLength={REASON_MAX}
          rows={3}
        />
      </form>
    </Dialog>
  );
}
