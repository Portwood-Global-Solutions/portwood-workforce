import { useState, type FormEvent } from 'react';
import type { ConsoleClient, WalkInResult } from '@/api/generated';
import { apiErrorMessage } from '@/api/ApiProvider';
import { useI18n } from '@/i18n';
import { Button, Dialog, Notice, TextField } from '@/ui';

export interface WalkInDialogProps {
  client: ConsoleClient;
  shiftId: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** After the walk-in is added: the result and the name typed. */
  onAdded: (result: WalkInResult, name: string) => void;
}

const EMPTY = { firstName: '', lastName: '', email: '', phone: '' };

/** Add walk-in: find the person by email, or name and phone, and check them in. */
export function WalkInDialog({
  client,
  shiftId,
  open,
  onOpenChange,
  onAdded,
}: WalkInDialogProps) {
  const { t } = useI18n();
  const [form, setForm] = useState(EMPTY);
  const [problem, setProblem] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const formId = 'pw-walk-in-form';

  const set = (name: keyof typeof EMPTY) => (value: string) =>
    setForm(current => ({ ...current, [name]: value }));

  const close = (next: boolean) => {
    if (!next) {
      setForm(EMPTY);
      setProblem(null);
    }
    onOpenChange(next);
  };

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const firstName = form.firstName.trim();
    const lastName = form.lastName.trim();
    if (!firstName || !lastName) {
      setProblem(t('dayOfRoster.walkIn.required'));
      return;
    }
    setBusy(true);
    setProblem(null);
    try {
      const result = await client.hours.addWalkIn({
        request: {
          shiftId,
          firstName,
          lastName,
          email: form.email.trim() || null,
          phone: form.phone.trim() || null,
        },
      });
      onAdded(result, `${firstName} ${lastName}`);
      close(false);
    } catch (error) {
      setProblem(apiErrorMessage(error, t));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={open}
      onOpenChange={close}
      title={t('dayOfRoster.walkIn.title')}
      description={t('dayOfRoster.walkIn.description')}
      actions={
        <Button
          variant="go"
          type="submit"
          form={formId}
          icon="add"
          label={t('dayOfRoster.walkIn.save')}
          busy={busy}
        />
      }
    >
      <form id={formId} onSubmit={submit} noValidate>
        <div role="alert">
          {problem && <Notice tone="danger" title={problem} />}
        </div>
        <TextField
          name="firstName"
          label={t('dayOfRoster.walkIn.firstName')}
          value={form.firstName}
          onChange={set('firstName')}
          maxLength={40}
          autoComplete="given-name"
          required
        />
        <TextField
          name="lastName"
          label={t('dayOfRoster.walkIn.lastName')}
          value={form.lastName}
          onChange={set('lastName')}
          maxLength={80}
          autoComplete="family-name"
          required
        />
        <TextField
          name="email"
          type="email"
          label={t('dayOfRoster.walkIn.email')}
          value={form.email}
          onChange={set('email')}
          maxLength={80}
          autoComplete="email"
        />
        <TextField
          name="phone"
          type="tel"
          label={t('dayOfRoster.walkIn.phone')}
          value={form.phone}
          onChange={set('phone')}
          maxLength={40}
          autoComplete="tel"
        />
      </form>
    </Dialog>
  );
}
