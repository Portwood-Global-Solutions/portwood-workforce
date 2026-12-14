import { useEffect, useState } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type {
  ConsoleClient,
  CredentialStatus,
  CredentialView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Notice,
  Page,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  CREDENTIALS_HELP,
  MAX_PICKED,
  pageCount,
  pageOf,
  summarize,
  TOO_MANY_KEY,
  typeKey,
  credentialWords,
} from './credentialReview';
import { ReviewDialog } from './ReviewDialog';
import './credential-review.css';

interface Message {
  tone: StatusTone;
  text: string;
}

/**
 * Credentials to check (#/training/credentials): Pending uploads, oldest first
 * as listCredentialsToVerify returns them, a page at a time.
 */
export function CredentialReviewScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t, formatDate } = i18n;
  const [rows, setRows] = useState<CredentialView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [open, setOpen] = useState<CredentialView | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
  const [busy, setBusy] = useState(false);
  usePageHelp(CREDENTIALS_HELP);

  useEffect(() => {
    let active = true;
    client.training.listCredentialsToVerify().then(
      found => {
        if (!active) return;
        setRows(found);
        setPage(0);
        setPicked(new Set());
        setState('ready');
      },
      () => active && setState('error')
    );
    return () => {
      active = false;
    };
  }, [client, attempt]);

  const retry = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const drop = (saved: Set<string>) => {
    const left = rows.filter(row => !saved.has(row.credentialId));
    setRows(left);
    setPicked(now => new Set([...now].filter(id => !saved.has(id))));
    setPage(now => Math.min(now, pageCount(left.length) - 1));
  };

  const togglePick = (id: string, on: boolean) => {
    setPicked(now => {
      const next = new Set(now);
      if (on) next.add(id);
      else next.delete(id);
      return next;
    });
  };

  const approvePicked = async () => {
    if (picked.size > MAX_PICKED) {
      setMessage({ tone: 'danger', text: t(TOO_MANY_KEY) });
      return;
    }
    setBusy(true);
    setMessage(null);
    try {
      const results = await client.training.decideCredentials({
        decision: { credentialIds: [...picked], status: 'Valid' },
      });
      const summary = summarize(results);
      drop(summary.saved);
      setMessage(
        summary.firstFailure
          ? {
              tone: 'warning',
              text: i18n.plural(
                'credentials.list.notChanged',
                summary.failedCount,
                { reason: t(summary.firstFailure) }
              ),
            }
          : {
              tone: 'success',
              text: i18n.plural(
                'credentials.list.approved',
                summary.saved.size
              ),
            }
      );
    } catch (error: unknown) {
      setMessage({ tone: 'danger', text: apiErrorMessage(error, t) });
    } finally {
      setBusy(false);
    }
  };

  const decided = (credential: CredentialView, status: CredentialStatus) => {
    drop(new Set([credential.credentialId]));
    setOpen(null);
<<<<<<< HEAD
    const words = credentialWords(credential, t);
=======
    const words = {
      name: credential.name ?? '',
      person: credential.contactName,
    };
>>>>>>> origin/MSG-003-feed-revocable
    setMessage({
      tone: 'success',
      text:
        status === 'Valid'
          ? i18n.plural('credentials.list.approved', 1)
          : t('credentials.list.rejected', words),
    });
  };

  const dateOf = (value?: string | null) =>
    value ? formatDate(value) : t('credentials.list.none');
<<<<<<< HEAD
  const words = (c: CredentialView) => credentialWords(c, t);
=======
  const words = (c: CredentialView) => ({
    name: c.name ?? '',
    person: c.contactName,
  });
>>>>>>> origin/MSG-003-feed-revocable
  const columns: TableColumn<CredentialView>[] = [
    {
      id: 'pick',
      header: t('credentials.list.pick'),
      cell: c => (
        <input
          type="checkbox"
          className="pw-checkbox__input"
          aria-label={t('credentials.list.pickOne', words(c))}
          checked={picked.has(c.credentialId)}
          onChange={event => togglePick(c.credentialId, event.target.checked)}
        />
      ),
    },
    {
      id: 'person',
      header: t('credentials.list.person'),
      cell: c => c.contactName,
      rowHeader: true,
    },
    { id: 'name', header: t('credentials.list.name'), cell: c => c.name },
    {
      id: 'type',
      header: t('credentials.list.type'),
      cell: c => t(typeKey(c.credentialType)),
    },
    {
      id: 'issued',
      header: t('credentials.list.issued'),
      cell: c => dateOf(c.issuedOn),
    },
    {
      id: 'expires',
      header: t('credentials.list.expires'),
      cell: c => dateOf(c.expiresOn),
    },
    {
      id: 'check',
      header: t('credentials.list.check'),
      cell: c => (
        <Button
          icon="chevron"
          iconPosition="end"
          label={t('credentials.list.open', words(c))}
          onClick={() => setOpen(c)}
        />
      ),
    },
  ];

  const pages = pageCount(rows.length);
  const allPicked = rows.length > 0 && picked.size === rows.length;
  const pickAll = (on: boolean) =>
    setPicked(on ? new Set(rows.map(row => row.credentialId)) : new Set());

  return (
    <Page
      title={t('credentials.list.title')}
      intro={t('credentials.list.intro')}
    >
      {message && (
        <Notice
          tone={message.tone}
          role={message.tone === 'danger' ? 'alert' : 'status'}
        >
          {message.text}
        </Notice>
      )}
      {rows.length > 0 && (
        <div className="pw-credential-review__bar">
          <label className="pw-credential-review__all">
            <input
              type="checkbox"
              className="pw-checkbox__input"
              checked={allPicked}
              onChange={event => pickAll(event.target.checked)}
            />
            {i18n.plural('credentials.list.pickAll', rows.length)}
          </label>
          <span role="status">
            {i18n.plural('credentials.list.picked', picked.size)}
          </span>
          <Button
            variant="go"
            icon="check"
            label={t('credentials.list.approvePicked')}
            busy={busy}
            busyLabel={t('credentials.list.approving')}
            disabled={picked.size === 0}
            onClick={() => void approvePicked()}
          />
        </div>
      )}
      <Table
        caption={t('credentials.list.caption')}
        columns={columns}
        rows={pageOf(rows, page)}
        rowKey={c => c.credentialId}
        state={state}
        emptyMessage={t('credentials.list.empty')}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav
          className="pw-credential-review__pager"
          aria-label={t('credentials.list.pager')}
        >
          <Button
            icon="back"
            label={t('credentials.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('credentials.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('credentials.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      <ReviewDialog
        client={client}
        credential={open}
        onClose={() => setOpen(null)}
        onDecided={decided}
      />
    </Page>
  );
}
