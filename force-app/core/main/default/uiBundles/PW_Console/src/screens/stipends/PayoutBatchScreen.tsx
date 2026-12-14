import { useEffect, useState } from 'react';
import { Link, useParams, useSearchParams } from 'react-router';
import type {
  ConsoleClient,
  FileLink,
  PayoutBatchDetail,
  PayoutBatchView,
  PayoutLine,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type TableColumn,
} from '@/ui';
import { ApprovePayoutBatch } from './ApprovePayoutBatch';
import { APPROVE_HELP } from './approveHelp';
import {
  BATCH_STATUS,
  BATCHES_ROUTE,
  errorMessageKey,
  money,
  STIPENDS_ROUTE,
} from './stipends';
import './stipends.css';

/** Only a link into the org itself: a path on this host, never another site. */
function orgLink(url: string): string | null {
  return url.startsWith('/') && !url.startsWith('//') ? url : null;
}

/**
 * A payout batch (#/stipends/batch/:batchId): its payouts 200 at a time, the ones over the yearly
 * limit listed first, Approve and send for a Draft batch (PRV-018), and Download CSV (PRV-007).
 */
export function PayoutBatchScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t } = i18n;
  const { batchId = '' } = useParams();
  const [params] = useSearchParams();
  const over = Number(params.get('over') ?? '0');
  const [detail, setDetail] = useState<PayoutBatchDetail | null>(null);
  const [batch, setBatch] = useState<PayoutBatchView | null>(null);
  const [payouts, setPayouts] = useState<PayoutLine[]>([]);
  const [heldLines, setHeldLines] = useState<PayoutLine[]>([]);
  const [approved, setApproved] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [file, setFile] = useState<FileLink | null>(null);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  usePageHelp(APPROVE_HELP, 2);

  useEffect(() => {
    let live = true;
    const load = async () => {
      const first = await client.providerSlots.getPayoutBatch({ batchId });
      const held =
        first.batch.overYearLimit > 0
          ? await client.providerSlots.getPayoutBatch({
              batchId,
              filter: 'Over Limit',
            })
          : null;
      if (!live) return;
      setDetail(first);
      setBatch(first.batch);
      setPayouts(first.payouts);
      setHeldLines(held?.payouts ?? []);
    };
    load().catch((error: unknown) => {
      if (live) setProblem(t(errorMessageKey(error)));
    });
    return () => {
      live = false;
    };
  }, [client, batchId, t]);

  const more = async () => {
    if (!detail?.nextPayoutId) return;
    setLoadingMore(true);
    try {
      const next = await client.providerSlots.getPayoutBatch({
        batchId,
        afterPayoutId: detail.nextPayoutId,
      });
      setDetail(next);
      setPayouts(rows => [...rows, ...next.payouts]);
    } catch (error: unknown) {
      setProblem(t(errorMessageKey(error)));
    } finally {
      setLoadingMore(false);
    }
  };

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
  const canApprove = detail?.canManage === true && batch?.status === 'Draft';
  const heldTotal = heldLines.reduce((sum, line) => sum + line.amount, 0);
  const columns: TableColumn<PayoutLine>[] = [
    {
      id: 'person',
      header: t('stipendsScreen.batch.person'),
      rowHeader: true,
      cell: line => line.contactName ?? '',
    },
    {
      id: 'amount',
      header: t('stipendsScreen.batch.amount'),
      align: 'end',
      cell: line => money(line.amount),
    },
    {
      id: 'hours',
      header: t('stipendsScreen.batch.hours'),
      align: 'end',
      cell: line =>
        typeof line.hours === 'number' ? i18n.formatNumber(line.hours) : '',
    },
    {
      id: 'limit',
      header: t('stipendsScreen.batch.limit'),
      cell: line =>
        line.overYearLimit ? (
          <StatusBadge
            tone="warning"
            label={t(
              line.status === 'Pending'
                ? 'stipendsScreen.batch.held'
                : 'stipendsScreen.batch.heldSent'
            )}
          />
        ) : (
          t('stipendsScreen.batch.underLimit')
        ),
    },
  ];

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
      {approved && (
        <Notice tone="success" role="status">
          {t('stipendsScreen.batch.approved')}
        </Notice>
      )}
      {batch && (
        <StatusBadge
          tone={BATCH_STATUS[batch.status].tone}
          label={t(BATCH_STATUS[batch.status].key)}
        />
      )}
      {batch?.status !== 'Draft' &&
        detail?.approvedByName &&
        detail.approvedOn && (
          <p>
            {t('stipendsScreen.batch.approvedBy', {
              name: detail.approvedByName,
              date: i18n.formatDate(detail.approvedOn),
            })}{' '}
            {detail.approvalNote &&
              t('stipendsScreen.batch.approvalNote', {
                note: detail.approvalNote,
              })}
          </p>
        )}
      {heldLines.length > 0 && (
        <Table
          caption={t('stipendsScreen.batch.heldCaption', {
            count: batch?.overYearLimit ?? heldLines.length,
          })}
          columns={columns}
          rows={heldLines}
          rowKey={line => line.payoutId}
        />
      )}
      {batch && (
        <Table
          caption={t('stipendsScreen.batch.caption', { count: batch.payouts })}
          columns={columns}
          rows={payouts}
          rowKey={line => line.payoutId}
        />
      )}
      {detail?.nextPayoutId && (
        <Button
          variant="plain"
          icon="down"
          label={t('stipendsScreen.batch.more')}
          busy={loadingMore}
          busyLabel={t('stipendsScreen.batch.more')}
          onClick={() => void more()}
        />
      )}
      {canApprove && batch && (
        <ApprovePayoutBatch
          client={client}
          batch={batch}
          heldTotal={heldTotal}
          onApproved={view => {
            setBatch(view);
            setApproved(true);
          }}
        />
      )}
      <div className="pw-stipends__download">
        <Button
          variant={canApprove ? 'plain' : 'go'}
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
      <Link to={BATCHES_ROUTE}>{t('stipendsScreen.batch.toList')}</Link>{' '}
      <Link to={STIPENDS_ROUTE}>{t('stipendsScreen.batch.back')}</Link>
    </Page>
  );
}
