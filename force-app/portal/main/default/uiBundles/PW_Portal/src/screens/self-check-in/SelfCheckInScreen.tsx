import { useEffect, useState, type FormEvent } from 'react';
import type { PortalClient, RosterActionResult } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Heading, Notice, TextField } from '@/ui';
import {
  ALREADY_IN,
  CODE_KEY,
  cleanCode,
  labelOf,
  localTime,
  locateWithBrowser,
  messageFor,
  SIGNED_OUT,
  tabStore,
  TOO_FAR,
  type Locate,
  type Place,
} from './selfCheckIn';
import './selfCheckIn.css';

export interface SelfCheckInScreenProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** The code from the QR link ({{site}}/#/check-in?code=...), if any. */
  code?: string | null;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Clears the stored session after an answer says it is gone (a 401). */
  onSessionExpired: () => void;
  /** Where the device is; the browser's location by default. */
  locate?: Locate;
}

type Outcome =
  | { kind: 'idle' }
  | { kind: 'askPlace' }
  | { kind: 'failed'; labelKey: string }
  | { kind: 'noPlace' }
  | { kind: 'done'; result: RosterActionResult | null };

/** {{site}}/#/check-in: scan the posted code, then check in (on the day, and near the place when the shift asks). */
export function SelfCheckInScreen({
  client,
  signedIn,
  code: linkCode,
  onSignIn,
  onSessionExpired,
  locate = locateWithBrowser,
}: SelfCheckInScreenProps) {
  const { t, formatTime } = useI18n();
  const [initialCode] = useState(
    () => cleanCode(linkCode) ?? cleanCode(tabStore()?.getItem(CODE_KEY)) ?? ''
  );
  const [code, setCode] = useState(initialCode);
  const [codeError, setCodeError] = useState(false);
  const [signedOut, setSignedOut] = useState(!signedIn);
  const [busy, setBusy] = useState(false);
  const [outcome, setOutcome] = useState<Outcome>({ kind: 'idle' });

  // With no session, keep the code for after sign-in, then go to Sign in.
  useEffect(() => {
    if (signedIn) return;
    if (initialCode) tabStore()?.setItem(CODE_KEY, initialCode);
    onSignIn();
  }, [signedIn, onSignIn, initialCode]);

  const finish = (result: RosterActionResult | null) => {
    tabStore()?.removeItem(CODE_KEY);
    setOutcome({ kind: 'done', result });
  };

  const checkIn = async (place?: Place) => {
    const shiftCode = cleanCode(code);
    if (!shiftCode) {
      setCodeError(true);
      return;
    }
    setBusy(true);
    try {
      const result = await client.hours.selfCheckIn({
        request: {
          shiftCode,
          latitude: place?.latitude ?? null,
          longitude: place?.longitude ?? null,
        },
      });
      finish(result);
    } catch (error: unknown) {
      const labelKey = labelOf(error);
      if (labelKey === SIGNED_OUT) {
        tabStore()?.setItem(CODE_KEY, shiftCode);
        setSignedOut(true);
        onSessionExpired();
      }
      if (labelKey === ALREADY_IN) finish(null);
      // The shift checks where people are: ask once, and only then.
      else if (labelKey === TOO_FAR && !place) setOutcome({ kind: 'askPlace' });
      else setOutcome({ kind: 'failed', labelKey });
    } finally {
      setBusy(false);
    }
  };

  const shareAndCheckIn = async () => {
    let place: Place;
    try {
      place = await locate();
    } catch {
      setOutcome({ kind: 'noPlace' });
      return;
    }
    await checkIn(place);
  };

  const submit = (event: FormEvent) => {
    event.preventDefault();
    setOutcome({ kind: 'idle' });
    void checkIn();
  };

  if (signedOut) {
    return (
      <main id="pw-main" className="pw-check-in">
        <Heading level={1}>{t('hours.checkIn.title')}</Heading>
        {outcome.kind === 'failed' && (
          <Notice tone="danger" role="alert">
            {t(messageFor(outcome.labelKey))}
          </Notice>
        )}
        <Notice tone="info">{t('hours.checkIn.signIn.needed')}</Notice>
        <Button
          variant="go"
          icon="next"
          label={t('hours.checkIn.signIn.go')}
          onClick={onSignIn}
        />
      </main>
    );
  }

  if (outcome.kind === 'done') {
    const at = outcome.result?.checkedInAt;
    return (
      <main id="pw-main" className="pw-check-in">
        <Heading level={1}>{t('hours.checkIn.title')}</Heading>
        <Notice tone="success" role="status">
          <p>{t('hours.checkIn.done')}</p>
          {at && (
            <p>
              {t('hours.checkIn.doneAt', { time: formatTime(localTime(at)) })}
            </p>
          )}
        </Notice>
      </main>
    );
  }

  const askPlace = outcome.kind === 'askPlace';
  return (
    <main id="pw-main" className="pw-check-in">
      <Heading level={1}>{t('hours.checkIn.title')}</Heading>
      <p className="pw-muted">{t('hours.checkIn.intro')}</p>
      {outcome.kind === 'failed' && (
        <Notice tone="danger" role="alert">
          {t(messageFor(outcome.labelKey))}
        </Notice>
      )}
      {outcome.kind === 'noPlace' && (
        <Notice tone="danger" role="alert">
          {t('hours.checkIn.where.failed')}
        </Notice>
      )}
      <form className="pw-check-in__form" noValidate onSubmit={submit}>
        <TextField
          name="shiftCode"
          label={t('hours.checkIn.code')}
          hint={t('hours.checkIn.codeHint')}
          value={code}
          maxLength={64}
          onChange={value => {
            setCode(value);
            setCodeError(false);
          }}
          error={codeError ? t('hours.checkIn.needCode') : undefined}
          required
        />
        {askPlace ? (
          <>
            <Notice tone="info" role="status">
              {t('hours.checkIn.where.ask')}
            </Notice>
            <Button
              variant="go"
              icon="place"
              label={t('hours.checkIn.where.share')}
              busy={busy}
              busyLabel={t('hours.checkIn.going')}
              onClick={() => void shareAndCheckIn()}
            />
          </>
        ) : (
          <Button
            type="submit"
            variant="go"
            icon="check"
            label={t('hours.checkIn.go')}
            busy={busy}
            busyLabel={t('hours.checkIn.going')}
          />
        )}
      </form>
    </main>
  );
}
