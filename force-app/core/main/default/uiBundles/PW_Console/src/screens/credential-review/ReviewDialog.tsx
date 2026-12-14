import { useState } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  CredentialStatus,
  CredentialView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  DateField,
  Dialog,
  Heading,
  Notice,
  TextAreaField,
} from '@/ui';
import {
  expiryProblem,
  credentialWords,
  isImage,
  NOTE_MAX,
  summarize,
  VALIDATION_KEY,
} from './credentialReview';

export interface ReviewDialogProps {
  client: ConsoleClient;
  credential: CredentialView | null;
  onClose: () => void;
  /** Called after the credential was saved as Valid or Failed. */
  onDecided: (credential: CredentialView, status: CredentialStatus) => void;
}

function FilePreview({ credential }: { credential: CredentialView }) {
  const { t } = useI18n();
  const file = credential.file;
  if (!file) {
    return <Notice tone="warning">{t('credentials.review.noFile')}</Notice>;
  }
<<<<<<< HEAD
  const words = credentialWords(credential, t);
=======
  const words = { name: credential.name ?? '', person: credential.contactName };
>>>>>>> origin/MSG-003-feed-revocable
  return (
    <figure className="pw-credential-review__file">
      {isImage(file.fileName) && (
        <img
          className="pw-credential-review__picture"
          src={file.downloadUrl}
          alt={t('credentials.review.fileAlt', words)}
        />
      )}
      <figcaption>
        <a href={file.downloadUrl} target="_blank" rel="noopener noreferrer">
          {t('credentials.review.openFile', { file: file.fileName })}
        </a>
      </figcaption>
    </figure>
  );
}

/** One credential: its file, the expiry date, and Approve or Reject. */
export function ReviewDialog({
  client,
  credential,
  onClose,
  onDecided,
}: ReviewDialogProps) {
  const { t } = useI18n();
  const [expiresOn, setExpiresOn] = useState('');
  const [note, setNote] = useState('');
  const [dateError, setDateError] = useState<string | undefined>();
  const [noteError, setNoteError] = useState<string | undefined>();
  const [failure, setFailure] = useState<string | undefined>();
  const [busy, setBusy] = useState<CredentialStatus | null>(null);
  const [shownId, setShownId] = useState<string | null>(null);

  // A new credential starts with its own expiry date and a clean form.
  if (credential && credential.credentialId !== shownId) {
    setShownId(credential.credentialId);
    setExpiresOn(credential.expiresOn ?? '');
    setNote('');
    setDateError(undefined);
    setNoteError(undefined);
    setFailure(undefined);
  }

  const close = (open: boolean) => {
    if (open || busy) return;
    setShownId(null);
    onClose();
  };

  const decide = async (status: CredentialStatus) => {
    if (!credential) return;
    const approving = status === 'Valid';
    const badDate = approving && expiryProblem(credential, expiresOn);
    const noReason = !approving && !note.trim();
    setDateError(badDate ? t(VALIDATION_KEY) : undefined);
    setNoteError(noReason ? t(VALIDATION_KEY) : undefined);
    if (badDate || noReason) return;
    setBusy(status);
    setFailure(undefined);
    try {
      const results = await client.training.decideCredentials({
        decision: {
          credentialIds: [credential.credentialId],
          status,
          expiresOn: approving ? expiresOn || null : null,
          note: approving ? null : note.trim(),
        },
      });
      const summary = summarize(results);
      if (summary.firstFailure) {
        setFailure(t(summary.firstFailure));
        return;
      }
      setShownId(null);
      onDecided(credential, status);
    } catch (error: unknown) {
      setFailure(apiErrorMessage(error, t));
    } finally {
      setBusy(null);
    }
  };

  const words = credential
<<<<<<< HEAD
    ? credentialWords(credential, t)
=======
    ? { name: credential.name ?? '', person: credential.contactName }
>>>>>>> origin/MSG-003-feed-revocable
    : { name: '', person: '' };

  return (
    <Dialog
      open={credential !== null}
      onOpenChange={close}
      title={t('credentials.review.title', words)}
      description={t('credentials.review.hint')}
      actions={
        <>
          <Button
            variant="stop"
            icon="close"
            label={t('credentials.review.reject')}
            busy={busy === 'Failed'}
            busyLabel={t('credentials.review.saving')}
            disabled={busy === 'Valid'}
            onClick={() => void decide('Failed')}
          />
          <Button
            variant="go"
            icon="check"
            label={t('credentials.review.approve')}
            busy={busy === 'Valid'}
            busyLabel={t('credentials.review.saving')}
            disabled={busy === 'Failed'}
            onClick={() => void decide('Valid')}
          />
        </>
      }
    >
      {credential && (
        <div className="pw-credential-review__dialog">
          {failure && (
            <Notice tone="danger" role="alert">
              {failure}
            </Notice>
          )}
          <Heading level={3}>{t('credentials.review.file')}</Heading>
          <FilePreview credential={credential} />
          <DateField
            name="expiresOn"
            label={t('credentials.review.expiresOn')}
            hint={t('credentials.review.expiresHint')}
            value={expiresOn}
            min={credential.issuedOn ?? undefined}
            onChange={value => {
              setExpiresOn(value);
              setDateError(undefined);
            }}
            error={dateError}
          />
          <TextAreaField
            name="note"
            label={t('credentials.review.reason')}
            hint={t('credentials.review.reasonHint')}
            value={note}
            onChange={value => {
              setNote(value);
              setNoteError(undefined);
            }}
            maxLength={NOTE_MAX}
            rows={3}
            error={noteError}
          />
        </div>
      )}
    </Dialog>
  );
}
