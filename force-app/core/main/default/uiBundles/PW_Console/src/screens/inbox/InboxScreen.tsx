import { useEffect, useRef, useState, type FormEvent } from 'react';
import { apiErrorMessage } from '@/api/ApiProvider';
import type { ConsoleClient, ThreadView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  CheckboxField,
  Heading,
  Notice,
  Page,
  StatusBadge,
  Table,
  TextAreaField,
  TextField,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  afterReply,
  INBOX_HELP,
  latestOf,
  MAX_THREADS,
  oldestFirst,
  pageCount,
  pageOf,
  REPLY_MAX,
  SEARCH_MAX,
  withReply,
} from './inbox';
import './inbox.css';

interface Message {
  tone: StatusTone;
  text: string;
}

interface Filter {
  searchText: string;
  unreadOnly: boolean;
}

/**
 * The inbox (#/inbox): conversations with volunteers, newest first as
 * listThreads returns them, and the open thread with a reply box.
 */
export function InboxScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t, formatDate, formatTime } = i18n;
  const [threads, setThreads] = useState<ThreadView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [listError, setListError] = useState<string | null>(null);
  const [page, setPage] = useState(0);
  const [search, setSearch] = useState('');
  const [unreadOnly, setUnreadOnly] = useState(false);
  const [filter, setFilter] = useState<Filter>({
    searchText: '',
    unreadOnly: false,
  });
  const [attempt, setAttempt] = useState(0);
  const [open, setOpen] = useState<ThreadView | null>(null);
  const [reply, setReply] = useState('');
  const [replyError, setReplyError] = useState<string | undefined>();
  const [message, setMessage] = useState<Message | null>(null);
  const [busy, setBusy] = useState(false);
  const threadHeading = useRef<HTMLHeadingElement>(null);
  const openId = open?.contactId;
  usePageHelp(INBOX_HELP);

  useEffect(() => {
    let active = true;
    client.messaging
      .listThreads({
        query: {
          unreadOnly: filter.unreadOnly,
          searchText: filter.searchText || null,
          limitCount: MAX_THREADS,
        },
      })
      .then(
        found => {
          if (!active) return;
          setThreads(found);
          setPage(0);
          setListError(null);
          setState('ready');
        },
        (error: unknown) => {
          if (!active) return;
          setListError(apiErrorMessage(error, t));
          setState('error');
        }
      );
    return () => {
      active = false;
    };
  }, [client, filter, attempt, t]);

  // Opening a thread moves focus to its heading, so keyboard and screen reader users land on it.
  useEffect(() => {
    if (openId) threadHeading.current?.focus();
  }, [openId]);

  const find = (event: FormEvent) => {
    event.preventDefault();
    setState('loading');
    setFilter({ searchText: search.trim(), unreadOnly });
  };

  const retry = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const openThread = (thread: ThreadView) => {
    setOpen(thread);
    setReply('');
    setReplyError(undefined);
    setMessage(null);
  };

  const send = async (event: FormEvent) => {
    event.preventDefault();
    if (!open) return;
    if (!reply.trim()) {
      setReplyError(t('inbox.reply.required'));
      return;
    }
    setBusy(true);
    setReplyError(undefined);
    setMessage(null);
    try {
      const sent = await client.messaging.replyToVolunteer({
        reply: {
          contactId: open.contactId,
          inReplyToId: latestOf(open)?.messageId ?? null,
          bodyText: reply,
        },
      });
      const answered = withReply(open, sent);
      setOpen(answered);
      setThreads(now => afterReply(now, answered));
      setPage(0);
      setReply('');
      setMessage({
        tone: 'success',
        text: t('inbox.reply.sent', { name: open.contactName }),
      });
    } catch (error: unknown) {
      setMessage({ tone: 'danger', text: apiErrorMessage(error, t) });
    } finally {
      setBusy(false);
    }
  };

  const whenOf = (value?: string | null) =>
    value ? `${formatDate(value)} ${formatTime(value)}` : '';
  const columns: TableColumn<ThreadView>[] = [
    {
      id: 'person',
      header: t('inbox.person'),
      cell: thread => thread.contactName,
      rowHeader: true,
    },
    {
      id: 'latest',
      header: t('inbox.latest'),
      cell: thread => latestOf(thread)?.preview ?? '',
    },
    {
      id: 'when',
      header: t('inbox.when'),
      cell: thread => whenOf(latestOf(thread)?.sentAt),
    },
    {
      id: 'status',
      header: t('inbox.status'),
      cell: thread =>
        thread.unread > 0 ? (
          <StatusBadge
            tone="warning"
            label={i18n.plural('inbox.unread', thread.unread)}
          />
        ) : (
          <StatusBadge tone="success" label={t('inbox.read')} />
        ),
    },
    {
      id: 'open',
      header: t('inbox.openHeader'),
      cell: thread => (
        <Button
          icon="chevron"
          iconPosition="end"
          label={t('inbox.open', { name: thread.contactName })}
          onClick={() => openThread(thread)}
        />
      ),
    },
  ];

  const pages = pageCount(threads.length);
  const notice = message && (
    <Notice
      tone={message.tone}
      role={message.tone === 'danger' ? 'alert' : 'status'}
    >
      {message.text}
    </Notice>
  );

  return (
    <Page title={t('inbox.title')} intro={t('inbox.intro')}>
      <form className="pw-inbox__filter" onSubmit={find} role="search">
        <TextField
          name="searchText"
          label={t('inbox.search')}
          value={search}
          onChange={setSearch}
          maxLength={SEARCH_MAX}
        />
        <CheckboxField
          name="unreadOnly"
          label={t('inbox.unreadOnly')}
          checked={unreadOnly}
          onChange={setUnreadOnly}
        />
        <Button type="submit" icon="list" label={t('inbox.find')} />
      </form>
      {!open && notice}
      {open && (
        <section className="pw-inbox__thread" aria-labelledby="pw-inbox-thread">
          <Heading
            level={2}
            id="pw-inbox-thread"
            ref={threadHeading}
            tabIndex={-1}
          >
            {t('inbox.thread.title', { name: open.contactName })}
          </Heading>
          <ol className="pw-inbox__messages">
            {oldestFirst(open).map(item => (
              <li
                key={item.messageId}
                className={
                  item.direction === 'Inbound'
                    ? 'pw-inbox__message pw-inbox__message--them'
                    : 'pw-inbox__message pw-inbox__message--us'
                }
              >
                <p className="pw-inbox__who">
                  {item.direction === 'Inbound'
                    ? t('inbox.thread.fromThem', { name: open.contactName })
                    : t('inbox.thread.fromUs')}{' '}
                  <span className="pw-inbox__when">{whenOf(item.sentAt)}</span>
                </p>
                <p className="pw-inbox__text">{item.preview}</p>
              </li>
            ))}
          </ol>
          {notice}
          <form onSubmit={event => void send(event)} noValidate>
            <TextAreaField
              name="reply"
              label={t('inbox.reply.label')}
              hint={t('inbox.reply.hint')}
              value={reply}
              onChange={setReply}
              maxLength={REPLY_MAX}
              rows={4}
              required
              error={replyError}
            />
            <div className="pw-inbox__actions">
              <Button
                type="submit"
                variant="go"
                icon="share"
                label={t('inbox.reply.send')}
                busy={busy}
                busyLabel={t('inbox.reply.sending')}
              />
              <Button
                icon="close"
                label={t('inbox.thread.close')}
                onClick={() => setOpen(null)}
              />
            </div>
          </form>
        </section>
      )}
      <Table
        caption={t('inbox.caption')}
        columns={columns}
        rows={pageOf(threads, page)}
        rowKey={thread => thread.contactId}
        state={state}
        emptyMessage={t('inbox.empty')}
        errorMessage={listError ?? undefined}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav className="pw-inbox__pages" aria-label={t('inbox.caption')}>
          <Button
            icon="back"
            label={t('inbox.previous')}
            disabled={page === 0}
            onClick={() => setPage(now => now - 1)}
          />
          <span role="status">
            {t('inbox.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('inbox.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(now => now + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
