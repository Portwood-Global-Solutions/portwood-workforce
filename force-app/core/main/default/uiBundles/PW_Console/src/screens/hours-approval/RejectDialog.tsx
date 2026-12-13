import { useState, type FormEvent } from 'react';
import { useI18n } from '@/i18n';
import { Button, Dialog, TextAreaField } from '@/ui';

/** Why Not Approved holds at most 255 characters (HoursDecision.note). */
const NOTE_MAX = 255;

export interface RejectDialogProps {
  open: boolean;
  busy: boolean;
  onOpenChange: (open: boolean) => void;
  onReject: (note: string) => void;
}

/** Asks for the reason the person will see. A blank reason never reaches the service. */
export function RejectDialog({
  open,
  busy,
  onOpenChange,
  onReject,
}: RejectDialogProps) {
  const { t } = useI18n();
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | undefined>();

  const close = (next: boolean) => {
    if (!next) {
      setNote('');
      setError(undefined);
    }
    onOpenChange(next);
  };

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const reason = note.trim();
    if (!reason) {
      setError(t('hours.error.reasonNeeded'));
      return;
    }
    onReject(reason);
  };

  return (
    <Dialog
      open={open}
      onOpenChange={close}
      title={t('hours.approval.rejectTitle')}
      description={t('hours.approval.rejectHint')}
      actions={
        <Button
          type="submit"
          form="pw-hours-reject"
          variant="go"
          icon="check"
          label={t('hours.approval.rejectSend')}
          busy={busy}
          busyLabel={t('hours.approval.saving')}
        />
      }
    >
      <form id="pw-hours-reject" noValidate onSubmit={submit}>
        <TextAreaField
          name="note"
          label={t('hours.approval.rejectReason')}
          value={note}
          onChange={value => {
            setNote(value);
            setError(undefined);
          }}
          maxLength={NOTE_MAX}
          rows={3}
          required
          error={error}
        />
      </form>
    </Dialog>
  );
}
