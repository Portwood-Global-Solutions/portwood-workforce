import { useEffect, useRef, useState, type FormEvent } from 'react';
import type { PortalClient, SignWaiverResult } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  CheckboxField,
  Heading,
  Icon,
  Notice,
  StatusBadge,
  TextField,
} from '@/ui';
import { SignaturePad, type SignaturePadHandle } from './SignaturePad';
import {
  inkToSend,
  isCheckForm,
  labelKeyOf,
  messageKeyFor,
  NOT_FOUND,
  sameWaiver,
  TEXT_CHANGED,
  TYPED_NAME_MAX,
  waiverParagraphs,
  waiverTitle,
  type WaiverToSign,
} from './signWaivers';

export const SIGN_HEADING_ID = 'pw-sign-waivers-open';

export interface SignWaiverFormProps {
  client: PortalClient;
  waiver: WaiverToSign;
  /** The waiver is signed. */
  onSigned: (result: SignWaiverResult) => void;
  /** A new version went live; the page shows it in place of the old one. */
  onNewVersion: (waiver: WaiverToSign) => void;
}

/** One waiver: read it to the end, agree, type a name, optionally draw, and Sign. */
export function SignWaiverForm({
  client,
  waiver,
  onSigned,
  onNewVersion,
}: SignWaiverFormProps) {
  const { t } = useI18n();
  const pad = useRef<SignaturePadHandle>(null);
  const [read, setRead] = useState(false);
  const [consent, setConsent] = useState(false);
  const [name, setName] = useState('');
  const [nameError, setNameError] = useState<string>();
  const [problem, setProblem] = useState<MessageKey>();
  const [busy, setBusy] = useState(false);

  const end = useRef<HTMLSpanElement>(null);

  // The reader has read it all once the end of the text comes into view as
  // they scroll the page. Text that fits on the screen is read as it shows.
  // The page remounts this form for a new version, so it starts unread.
  useEffect(() => {
    const marker = end.current;
    if (!marker) return undefined;
    if (typeof IntersectionObserver !== 'function') {
      const frame = requestAnimationFrame(() => setRead(true));
      return () => cancelAnimationFrame(frame);
    }
    const watch = new IntersectionObserver(entries => {
      if (entries.some(entry => entry.isIntersecting)) setRead(true);
    });
    watch.observe(marker);
    return () => watch.disconnect();
  }, []);

  useEffect(() => {
    document.getElementById(SIGN_HEADING_ID)?.focus();
  }, [waiver.templateId]);

  const sign = async (event: FormEvent) => {
    event.preventDefault();
    setProblem(undefined);
    const typed = name.trim();
    setNameError(typed ? undefined : t('signWaivers.sign.nameMissing'));
    if (!read) {
      setProblem('waiver.error.notScrolled');
      return;
    }
    if (!consent) {
      setProblem('waiver.error.consentMissing');
      return;
    }
    if (!typed) return;
    setBusy(true);
    try {
      const result = await client.waiver.signWaiver({
        request: {
          templateId: waiver.templateId,
          forContactId: waiver.forContactId,
          typedName: typed,
          inkImage: inkToSend(pad.current?.toDataUrl()),
          consentGiven: consent,
          scrolledToEnd: read,
          textDigestShown: waiver.textDigest,
          ...(isCheckForm(waiver)
            ? { backgroundCheckId: waiver.backgroundCheckId }
            : {}),
        },
      });
      onSigned(result);
    } catch (error) {
      setProblem(
        isCheckForm(waiver) && labelKeyOf(error) === NOT_FOUND
          ? 'signWaivers.checkForm.notFound'
          : messageKeyFor(error, 'signWaivers.error.sign')
      );
      if (labelKeyOf(error) === TEXT_CHANGED) {
        try {
          const fresh = await client.waiver.listWaiversToSign({
            forContactId: waiver.forContactId,
          });
          const next = sameWaiver(fresh, waiver);
          if (next) onNewVersion(next);
        } catch {
          // The message already says to read the new version; the list
          // shows it the next time it loads.
        }
      }
    } finally {
      setBusy(false);
    }
  };

  const paragraphs = waiverParagraphs(waiver.bodyHtml);

  return (
    <form className="pw-sign-waivers__form" onSubmit={sign} noValidate>
      <div className="pw-sign-waivers__head">
        <Heading level={2} id={SIGN_HEADING_ID} tabIndex={-1}>
          {waiverTitle(waiver, t)}
        </Heading>
        <p className="pw-sign-waivers__meta">
          <span>{t('signWaivers.version', { version: waiver.version })}</span>
          <span>
            {t('signWaivers.sign.for', { name: waiver.forContactName })}
          </span>
        </p>
        {isCheckForm(waiver) && (
          <p className="pw-sign-waivers__note">
            {t('signWaivers.checkForm.note')}
          </p>
        )}
        {waiver.guardianSigning && (
          <div className="pw-sign-waivers__guardian">
            <StatusBadge tone="info" label={t('signWaivers.signer.guardian')} />
            <p>
              {t('signWaivers.sign.guardianNote', {
                name: waiver.forContactName,
              })}
            </p>
          </div>
        )}
      </div>
      {problem && (
        <Notice tone="danger" role="alert">
          {t(problem)}
        </Notice>
      )}
      <div
        className="pw-sign-waivers__text"
        role="region"
        aria-label={t('signWaivers.sign.text')}
        data-testid="waiver-text"
      >
        {paragraphs.map((text, index) => (
          <p key={index}>{text}</p>
        ))}
        <span ref={end} className="pw-sign-waivers__end" />
      </div>
      <p className="pw-sign-waivers__read" role="status">
        {read ? (
          <>
            <Icon name="success" size="sm" />
            {t('signWaivers.sign.readDone')}
          </>
        ) : (
          <>
            <Icon name="down" size="sm" />
            {t('signWaivers.sign.readHint')}
          </>
        )}
      </p>
      <CheckboxField
        name="consent"
        required
        label={t(
          isCheckForm(waiver)
            ? 'signWaivers.checkForm.consent'
            : 'signWaivers.sign.consent'
        )}
        checked={consent}
        onChange={setConsent}
      />
      <TextField
        name="typedName"
        required
        label={t(
          waiver.guardianSigning
            ? 'signWaivers.sign.guardianName'
            : 'signWaivers.sign.name'
        )}
        hint={t('signWaivers.sign.nameHint')}
        error={nameError}
        value={name}
        maxLength={TYPED_NAME_MAX}
        autoComplete="name"
        onChange={value => {
          setName(value);
          if (value.trim()) setNameError(undefined);
        }}
      />
      <SignaturePad ref={pad} />
      <div>
        <Button
          type="submit"
          variant="go"
          icon="waiver"
          label={t('signWaivers.sign.go')}
          busy={busy}
          busyLabel={t('signWaivers.sign.busy')}
        />
      </div>
    </form>
  );
}
