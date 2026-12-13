import { useEffect, useState } from 'react';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import { useI18n, type MessageKey } from '@/i18n';
import { SIGN_IN_PATH } from '@/portal/session';
import { ButtonLink, Notice, Page } from '@/ui';
import { labelKeyOf, MY_PROFILE_PATH } from '../my-profile/myProfile';
import { confirmOnce, EMAIL_CHANGED, RATE_LIMITED } from './confirmEmail';

type Outcome =
  | { state: 'checking' }
  | { state: 'done'; key: MessageKey; changed: boolean }
  | { state: 'failed'; key: MessageKey };

/**
 * Confirm email (#/confirm-email): sends the key from an email change link to
 * confirmEmailChange and says what happens next. A link from the current
 * email asks the volunteer to check the new one; a link from the new email
 * changes it and ends every sign-in. Any link that does not work gets the
 * same words.
 */
export function ConfirmEmailScreen() {
  const client = usePortalClient();
  const session = useSessionStore();
  const { t, has } = useI18n();
  const [outcome, setOutcome] = useState<Outcome>({ state: 'checking' });

  useEffect(() => {
    let active = true;
    // Opened without a key: the same answer as a key that does not work.
    const sent =
      confirmOnce(linkKey =>
        client.portalIdentity.confirmEmailChange({ linkKey })
      ) ?? Promise.reject(new Error('No link key'));
    sent.then(
      answer => {
        if (!active) return;
        const changed = answer.messageKey === EMAIL_CHANGED;
        // The change ended every sign-in, this tab's too.
        if (changed) session.clear();
        setOutcome({
          state: 'done',
          changed,
          key: has(answer.messageKey)
            ? answer.messageKey
            : 'myProfile.email.checkNew',
        });
      },
      error => {
        if (!active) return;
        setOutcome({
          state: 'failed',
          key:
            labelKeyOf(error) === RATE_LIMITED
              ? 'shared.error.rateLimited'
              : 'confirmEmail.failed',
        });
      }
    );
    return () => {
      active = false;
    };
  }, [client, session, has]);

  return (
    <Page title={t('confirmEmail.title')} width="measure">
      {outcome.state === 'checking' && (
        <Notice tone="info" role="status">
          {t('confirmEmail.checking')}
        </Notice>
      )}
      {outcome.state === 'done' && (
        <>
          <Notice tone="success" role="status">
            {t(outcome.key)}
          </Notice>
          {outcome.changed && (
            <ButtonLink
              to={SIGN_IN_PATH}
              variant="go"
              icon="next"
              iconPosition="end"
              label={t('portal.shell.signIn')}
            />
          )}
        </>
      )}
      {outcome.state === 'failed' && (
        <>
          <Notice tone="danger" role="alert">
            {t(outcome.key)}
          </Notice>
          <ButtonLink
            to={`/${MY_PROFILE_PATH}`}
            icon="people"
            label={t('confirmEmail.toProfile')}
          />
        </>
      )}
    </Page>
  );
}
