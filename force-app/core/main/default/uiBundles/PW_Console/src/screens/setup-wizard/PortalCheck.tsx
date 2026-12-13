import { useState } from 'react';
import type { ConsoleClient, SetupCheckResult } from '@/api/generated';
import { en } from '@/i18n/generated/catalog';
import { useI18n, type MessageKey } from '@/i18n';
import { readSfdcEnv } from '@/host/sfdcEnv';
import { Button, Icon, Notice } from '@/ui';
import { setupErrorKey } from './setupAnswers';

/** A Setup page link, on the org's Lightning host when the service gives a path. */
export function setupPageUrl(setupUrl: string, orgUrl: string): string {
  return setupUrl.startsWith('/') ? `${orgUrl}${setupUrl}` : setupUrl;
}

function messageKey(key: string): MessageKey {
  return key in en ? (key as MessageKey) : 'common.error.generic';
}

type Answer = { result: SetupCheckResult } | { error: MessageKey };

/**
 * The Portal step: a link to the Setup page that turns on Digital Experiences,
 * and Check it worked, which asks the service and says what to fix.
 */
export function PortalCheck({
  client,
  done,
  setupUrl,
}: {
  client: ConsoleClient;
  done: boolean;
  setupUrl?: string;
}) {
  const { t } = useI18n();
  const [busy, setBusy] = useState(false);
  const [answer, setAnswer] = useState<Answer | null>(null);
  const passed =
    answer && 'result' in answer ? answer.result.passed : done && !answer;

  async function check() {
    setBusy(true);
    try {
      const result = await client.setup.verifySetupStep({ stepKey: 'Portal' });
      setAnswer({ result });
    } catch (error) {
      setAnswer({ error: setupErrorKey(error) });
    } finally {
      setBusy(false);
    }
  }

  let notice = null;
  if (passed) {
    notice = (
      <Notice tone="success" role="status">
        <p>{t('setupScreen.portal.on')}</p>
      </Notice>
    );
  } else if (answer) {
    const key =
      'error' in answer ? answer.error : messageKey(answer.result.messageKey);
    notice = (
      <Notice tone="warning" role="alert">
        <p>{t(key)}</p>
      </Notice>
    );
  }

  return (
    <div className="pw-setup-portal">
      {notice}
      {!passed && setupUrl && (
        <p>
          <a
            className="pw-setup-portal__link"
            href={setupPageUrl(setupUrl, readSfdcEnv().orgUrl ?? '')}
            target="_blank"
            rel="noreferrer"
          >
            <Icon name="link" />
            {t('setupScreen.portal.open')}
          </a>
        </p>
      )}
      {!passed && (
        <Button
          icon="check"
          label={t('setupScreen.portal.check')}
          busy={busy}
          busyLabel={t('setupScreen.portal.checking')}
          onClick={check}
        />
      )}
    </div>
  );
}
