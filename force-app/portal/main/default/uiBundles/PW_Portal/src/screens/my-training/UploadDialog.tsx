import { useState, type FormEvent } from 'react';
import type { CredentialView, PortalClient, UploadType } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  DateField,
  Dialog,
  FileField,
  Notice,
  RadioCards,
  TextField,
} from '@/ui';
import {
  checkUpload,
  errorKey,
  NAME_MAX,
  readBase64,
  UPLOAD_TYPES,
  type UploadAnswers,
  type UploadProblems,
} from './myTraining';

export interface UploadDialogProps {
  client: PortalClient;
  open: boolean;
  onClose: () => void;
  onSent: (credential: CredentialView) => void;
}

const EMPTY: UploadAnswers = {
  credentialType: 'Certification',
  name: '',
  issuedOn: '',
  expiresOn: '',
  file: null,
};

const FORM_ID = 'pw-upload-credential';

/** The Upload box: a card or license with its dates and a photo, sent for a check. */
export function UploadDialog({
  client,
  open,
  onClose,
  onSent,
}: UploadDialogProps) {
  const { t } = useI18n();
  const [answers, setAnswers] = useState<UploadAnswers>(EMPTY);
  const [problems, setProblems] = useState<UploadProblems>({});
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [busy, setBusy] = useState(false);

  const set = <K extends keyof UploadAnswers>(
    field: K,
    value: UploadAnswers[K]
  ) => {
    setAnswers(now => ({ ...now, [field]: value }));
    setProblems(now => ({ ...now, [field]: undefined }));
  };
  const problem = (field: keyof UploadAnswers) => {
    const key = problems[field];
    return key ? t(key) : undefined;
  };

  const close = (keepOpen: boolean) => {
    if (keepOpen || busy) return;
    setAnswers(EMPTY);
    setProblems({});
    setFailure(null);
    onClose();
  };

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const found = checkUpload(answers);
    setProblems(found);
    const first = Object.values(found)[0];
    setFailure(first ?? null);
    if (first || !answers.file) return;
    setBusy(true);
    try {
      const credential = await client.training.uploadCredential({
        upload: {
          credentialType: answers.credentialType as UploadType,
          name: answers.name.trim(),
          issuedOn: answers.issuedOn,
          expiresOn: answers.expiresOn || null,
          file: {
            fileName: answers.file.name,
            fileBase64: await readBase64(answers.file),
          },
        },
      });
      setAnswers(EMPTY);
      setFailure(null);
      onSent(credential);
    } catch (error: unknown) {
      setFailure(errorKey(error));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Dialog
      open={open}
      onOpenChange={close}
      title={t('myTraining.upload.title')}
      description={t('myTraining.upload.hint')}
      actions={
        <Button
          type="submit"
          form={FORM_ID}
          variant="go"
          icon="upload"
          label={t('myTraining.upload.send')}
          busy={busy}
          busyLabel={t('myTraining.upload.sending')}
        />
      }
    >
      <form id={FORM_ID} noValidate onSubmit={event => void submit(event)}>
        {failure && (
          <Notice tone="danger" role="alert">
            {t(failure)}
          </Notice>
        )}
        <RadioCards
          name="credentialType"
          label={t('myTraining.upload.type')}
          required
          value={answers.credentialType}
          onChange={value => set('credentialType', value)}
          options={UPLOAD_TYPES.map(type => ({
            value: type.value,
            label: t(type.key),
          }))}
          error={problem('credentialType')}
        />
        <TextField
          name="name"
          label={t('myTraining.upload.name')}
          hint={t('myTraining.upload.nameHint')}
          required
          maxLength={NAME_MAX}
          value={answers.name}
          onChange={value => set('name', value)}
          error={problem('name')}
        />
        <DateField
          name="issuedOn"
          label={t('myTraining.upload.issuedOn')}
          required
          value={answers.issuedOn}
          onChange={value => set('issuedOn', value)}
          error={problem('issuedOn')}
        />
        <DateField
          name="expiresOn"
          label={t('myTraining.upload.expiresOn')}
          hint={t('myTraining.upload.expiresHint')}
          min={answers.issuedOn || undefined}
          value={answers.expiresOn}
          onChange={value => set('expiresOn', value)}
          error={problem('expiresOn')}
        />
        <FileField
          name="file"
          label={t('myTraining.upload.file')}
          hint={t('myTraining.upload.fileHint')}
          required
          accept="image/*,application/pdf"
          files={answers.file ? [answers.file] : []}
          onChange={files => set('file', files[0] ?? null)}
          error={problem('file')}
        />
      </form>
    </Dialog>
  );
}
