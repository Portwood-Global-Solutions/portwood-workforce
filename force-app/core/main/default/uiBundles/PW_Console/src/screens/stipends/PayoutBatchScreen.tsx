import { useState } from 'react';
import { Link, useParams, useSearchParams } from 'react-router';
import type { ConsoleClient, FileLink } from '@/api/generated';
import { useI18n } from '@/i18n';
import { Button, Notice, Page, usePageHelp } from '@/ui';
import { errorMessageKey, STIPENDS_HELP, STIPENDS_ROUTE } from './stipends';
import './stipends.css';

/** Only a link into the org itself: a path on this host, never another site. */
function orgLink(url: string): string | null {
  return url.startsWith('/') && !url.startsWith('//') ? url : null;
}

/** A payout batch (#/stipends/batch/:batchId): Download CSV for the payment tool. */
export function PayoutBatchScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t } = i18n;
  const { batchId = '' } = useParams();
  const [params] = useSearchParams();
  const over = Number(params.get('over') ?? '0');
  const [file, setFile] = useState<FileLink | null>(null);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  usePageHelp(STIPENDS_HELP, 5);

  const download = async () => {
    setBusy(true);
    setProblem(null);
    try {
      setFile(await client.providerSlots.exportPayoutCsv({ batchId }));
    } catch (error: unknown) {
      setProblem(t(errorMessageKey(error)));
    } finally {
      setBusy(false);
    }
  };

  const href = file ? orgLink(file.downloadUrl) : null;

  return (
    <Page
      title={t('stipendsScreen.batch.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="check"
      intro={t('stipendsScreen.batch.intro')}
      width="measure"
    >
      {over > 0 && (
        <Notice tone="warning">
          {i18n.plural('stipendsScreen.payout.overLimit', over)}
        </Notice>
      )}
      {problem && (
        <Notice tone="danger" role="alert">
          {problem}
        </Notice>
      )}
      <div className="pw-stipends__download">
        <Button
          variant="go"
          icon="upload"
          label={t('stipendsScreen.batch.download')}
          busy={busy}
          busyLabel={t('stipendsScreen.batch.making')}
          onClick={() => void download()}
        />
        {href && file && (
          <a href={href} download={file.fileName}>
            {t('stipendsScreen.batch.ready', { file: file.fileName })}
          </a>
        )}
      </div>
      <Link to={STIPENDS_ROUTE}>{t('stipendsScreen.batch.back')}</Link>
    </Page>
  );
}
