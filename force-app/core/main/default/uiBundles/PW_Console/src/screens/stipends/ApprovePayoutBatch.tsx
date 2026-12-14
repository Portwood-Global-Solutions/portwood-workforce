import { useState } from 'react';
import {
  PwApiError,
  type ConsoleClient,
  type PayoutBatchView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, CheckboxField, Dialog, Notice, TextAreaField } from '@/ui';
import { errorMessageKey, money, NOTE_MAX, resultKey } from './stipends';

const NEEDS_NOTE = 'PW_Error_Prv_Needs_Note';

export interface ApprovePayoutBatchProps {
  client: ConsoleClient;
  batch: PayoutBatchView;
  /** The total of the payouts over the yearly limit, which stay held unless sent too. */
  heldTotal: number;
  onApproved: (batch: PayoutBatchView) => void;
}

/** Approve and send (PRV-018, A32 RT-24): held payouts stay held unless a note says why; asks once. */
export function ApprovePayoutBatch({
  client,
  batch,
  heldTotal,
  onApproved,
}: ApprovePayoutBatchProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const [sendHeld, setSendHeld] = useState(false);
  const [note, setNote] = useState('');
  const [noteError, setNoteError] = useState<string | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const [asking, setAsking] = useState(false);
  const [busy, setBusy] = useState(false);

  const held = batch.overYearLimit;
  const count = sendHeld ? batch.payouts : batch.payouts - held;
  const total = sendHeld ? batch.total : batch.total - heldTotal;

  const ask = () => {
    setProblem(null);
    if (sendHeld && note.trim() === '') {
      setNoteError(t(resultKey(NEEDS_NOTE)));
      return;
    }
    setNoteError(null);
    setAsking(true);
  };

  const approve = async () => {
    setAsking(false);
    setBusy(true);
    try {
      onApproved(
        await client.providerSlots.approvePayoutBatch({
          batchId: batch.batchId,
          overLimit: sendHeld ? 'Send' : 'Hold',
          note: note.trim() || null,
        })
      );
    } catch (error: unknown) {
      const message = t(errorMessageKey(error));
      if (error instanceof PwApiError && error.labelKey === NEEDS_NOTE) {
        setNoteError(message);
      } else {
        setProblem(message);
      }
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="pw-stipends__approve">
      {held > 0 && (
        <CheckboxField
          name="sendHeld"
          label={t('stipendsScreen.batch.sendHeld')}
          checked={sendHeld}
          onChange={setSendHeld}
        />
      )}
      {held > 0 && sendHeld && (
        <TextAreaField
          name="note"
          label={t('stipendsScreen.batch.note')}
          hint={t('stipendsScreen.batch.noteHint')}
          value={note}
          maxLength={NOTE_MAX}
          required
          error={noteError ?? undefined}
          onChange={setNote}
        />
      )}
      {problem && (
        <Notice tone="danger" role="alert">
          {problem}
        </Notice>
      )}
      <Button
        variant="go"
        icon="publish"
        label={t('stipendsScreen.batch.approve')}
        busy={busy}
        busyLabel={t('stipendsScreen.batch.approving')}
        onClick={ask}
      />
      <Dialog
        open={asking}
        onOpenChange={setAsking}
        title={t('stipendsScreen.batch.approve')}
        description={i18n.plural('stipendsScreen.batch.confirm', count, {
          total: money(total),
        })}
        actions={
          <Button
            variant="go"
            icon="publish"
            label={t('stipendsScreen.batch.confirmYes')}
            onClick={() => void approve()}
          />
        }
      />
    </div>
  );
}
