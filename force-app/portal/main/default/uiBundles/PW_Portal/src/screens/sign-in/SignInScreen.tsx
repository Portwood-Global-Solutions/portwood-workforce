import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useI18n, type MessageKey } from '@/i18n';
import { Button, Icon, LinkButton, Notice, Page, TextField } from '@/ui';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import {
  PwApiError,
  type PortalIdentityClient,
  type PortalSessionInfo,
} from '@/api/generated';
import { describeDevice } from './signInAddress';

/** The three public sign-in operations the page calls. */
export type SignInOperations = Pick<
  PortalIdentityClient,
  'requestSignIn' | 'exchangeLink' | 'exchangeCode'
>;

export interface SignInScreenProps {
  /** The generated Portal client's identity operations, on the portal's transport. */
  identity: SignInOperations;
  /** Keeps the new session for this tab and opens the portal. */
  onSignedIn: (session: PortalSessionInfo) => void;
  /** A link key taken from the address before the router started (takeLinkKey). */
  linkKey?: string | null;
  /** The browser's user agent, for the device name. Tests pass their own. */
  userAgent?: string;
}

const MAX_EMAIL = 80;
const DEFAULT_CODE_LENGTH = 8;
/** Room for the spaces and dashes people paste between the numbers. */
const CODE_SEPARATORS = /[\s-]/g;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const UNEXPECTED: MessageKey = 'shared.error.unexpected';

/** The catalog key for a failed call: the label the org sent, else "something went wrong". */
export function signInErrorKey(error: unknown): MessageKey {
  if (error instanceof PwApiError) {
    return (
      (keyByCustomLabel[error.labelKey] as MessageKey | undefined) ?? UNEXPECTED
    );
  }
  return UNEXPECTED;
}

type Step = 'email' | 'code' | 'link';

/**
 * Sign in by email. Step 1 asks for the email and sends a link and a code; step 2
 * takes the code. Opening the link skips both. Every email gets the same words,
 * known or not, and the page never sends a session on these public calls.
 */
export function SignInScreen({
  identity,
  onSignedIn,
  linkKey,
  userAgent = globalThis.navigator?.userAgent ?? '',
}: SignInScreenProps) {
  const { t } = useI18n();
  const [step, setStep] = useState<Step>(linkKey ? 'link' : 'email');
  const [email, setEmail] = useState('');
  const [code, setCode] = useState('');
  const [codeLength, setCodeLength] = useState(DEFAULT_CODE_LENGTH);
  const [fieldError, setFieldError] = useState<string | undefined>();
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [resent, setResent] = useState(false);
  const [busy, setBusy] = useState(false);
  const deviceLabel = describeDevice(userAgent, t);
  const linkStarted = useRef<string | null>(null);

  useEffect(() => {
    // The link works once, so a second effect run (StrictMode) must not send it again.
    if (!linkKey || linkStarted.current === linkKey) return;
    linkStarted.current = linkKey;
    identity
      .exchangeLink({ linkKey, deviceLabel })
      .then(onSignedIn)
      .catch((error: unknown) => {
        setFailure(signInErrorKey(error));
        setStep('email');
      });
  }, [identity, linkKey, deviceLabel, onSignedIn]);

  async function sendLink() {
    const address = email.trim();
    if (address.length > MAX_EMAIL || !EMAIL.test(address)) {
      setFieldError(t('signIn.email.invalid'));
      return false;
    }
    setFieldError(undefined);
    setFailure(null);
    setBusy(true);
    try {
      const ack = await identity.requestSignIn({ request: { email: address } });
      setCodeLength(
        Number.isInteger(ack.codeLength) && ack.codeLength > 0
          ? ack.codeLength
          : DEFAULT_CODE_LENGTH
      );
      return true;
    } catch (error) {
      setFailure(signInErrorKey(error));
      return false;
    } finally {
      setBusy(false);
    }
  }

  async function onSendLink(event: FormEvent) {
    event.preventDefault();
    if (busy) return;
    if (await sendLink()) {
      setCode('');
      setResent(false);
      setStep('code');
    }
  }

  async function onResend() {
    if (busy) return;
    setResent(false);
    if (await sendLink()) setResent(true);
  }

  async function onSignIn(event: FormEvent) {
    event.preventDefault();
    if (busy) return;
    const digits = code.replace(CODE_SEPARATORS, '');
    if (digits.length !== codeLength || !/^\d+$/.test(digits)) {
      setFieldError(t('signIn.code.invalid', { count: codeLength }));
      return;
    }
    setFieldError(undefined);
    setFailure(null);
    setResent(false);
    setBusy(true);
    try {
      const session = await identity.exchangeCode({
        exchange: { email: email.trim(), code: digits },
        deviceLabel,
      });
      onSignedIn(session);
    } catch (error) {
      setFailure(signInErrorKey(error));
    } finally {
      setBusy(false);
    }
  }

  function changeEmail() {
    setStep('email');
    setCode('');
    setFieldError(undefined);
    setFailure(null);
    setResent(false);
  }

  const problem = failure && (
    <Notice tone="danger" role="alert">
      <p>{t(failure)}</p>
    </Notice>
  );

  return (
    <main id="pw-main">
      <Page title={t('signIn.title')} intro={t('signIn.intro')} width="measure">
        {step === 'link' && (
          <p role="status" className="pw-muted">
            <Icon name="loading" size="sm" />
            {t('signIn.link.working')}
          </p>
        )}

        {step === 'email' && (
          <form noValidate onSubmit={onSendLink}>
            {problem}
            <TextField
              name="email"
              type="email"
              autoComplete="email"
              label={t('signIn.email.label')}
              hint={t('signIn.email.hint')}
              error={fieldError}
              maxLength={MAX_EMAIL}
              required
              value={email}
              onChange={setEmail}
            />
            <Button
              type="submit"
              variant="go"
              icon="next"
              iconPosition="end"
              label={t('signIn.send')}
              busy={busy}
              busyLabel={t('signIn.sending')}
            />
          </form>
        )}

        {step === 'code' && (
          <form noValidate onSubmit={onSignIn}>
            <Notice tone="info" title={t('signIn.check.title')} role="status">
              <p>{t('signIn.check.body', { email: email.trim() })}</p>
            </Notice>
            {problem}
            {resent && (
              <Notice tone="success" role="status">
                <p>{t('signIn.resent')}</p>
              </Notice>
            )}
            <TextField
              name="code"
              autoComplete="one-time-code"
              inputMode="numeric"
              label={t('signIn.code.label')}
              hint={t('signIn.code.hint', { count: codeLength })}
              error={fieldError}
              maxLength={codeLength * 2}
              required
              value={code}
              onChange={setCode}
            />
            <Button
              type="submit"
              variant="go"
              icon="check"
              label={t('signIn.submit')}
              busy={busy}
              busyLabel={t('signIn.submitting')}
            />
            <p>
              <LinkButton
                icon="retry"
                label={t('signIn.resend')}
                onClick={onResend}
              />
            </p>
            <p>
              <LinkButton
                action="back"
                icon="back"
                label={t('signIn.changeEmail')}
                onClick={changeEmail}
              />
            </p>
          </form>
        )}
      </Page>
    </main>
  );
}
