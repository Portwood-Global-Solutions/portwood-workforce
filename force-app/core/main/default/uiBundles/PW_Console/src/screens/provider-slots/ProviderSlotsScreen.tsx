import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import type { ConsoleClient, SlotStatus } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  HowItWorks,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  errorMessageKey,
  kindKey,
  pageCount,
  pageOf,
  SETUP_ROUTE,
  setupLink,
  SLOTS_HELP,
  slotKey,
  sortSlots,
} from './providerSlots';
import './provider-slots.css';

interface Message {
  tone: StatusTone;
  text: string;
}

/**
 * Providers (#/provider-slots): each slot, its adapter, Ready or Off, with Set
 * up and Send a test. The service does not store tests, so Last test shows
 * only a test sent on this visit.
 */
export function ProviderSlotsScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t, formatTime } = i18n;
  const [rows, setRows] = useState<SlotStatus[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(0);
  const [testing, setTesting] = useState<string | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
  const [sentAt, setSentAt] = useState<Record<string, Date>>({});
  usePageHelp(SLOTS_HELP);

  useEffect(() => {
    let active = true;
    client.providerSlots.getSlotStatuses().then(
      found => {
        if (!active) return;
        setRows(sortSlots(found));
        setPage(0);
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

  const slotWords = (row: SlotStatus) => t(slotKey(row.slot));

  const sendTest = async (row: SlotStatus) => {
    setTesting(row.slot);
    setMessage(null);
    try {
      const answered = await client.providerSlots.sendTestRequest({
        slot: row.slot,
      });
      setRows(now =>
        now.map(item =>
          item.slot === row.slot ? { ...item, ...answered } : item
        )
      );
      setSentAt(now => ({
        ...now,
        [row.slot]: answered.lastTestAt
          ? new Date(answered.lastTestAt)
          : new Date(),
      }));
      setMessage({
        tone: 'success',
        text: t('slotsScreen.list.tested', { slot: slotWords(row) }),
      });
    } catch (error: unknown) {
      setMessage({ tone: 'danger', text: t(errorMessageKey(error)) });
    } finally {
      setTesting(null);
    }
  };

  const adapterWords = (row: SlotStatus) => {
    if (!row.adapterName) return t('slotsScreen.list.noAdapter');
    const kind = t(kindKey(row.adapterKind));
    return row.adapterName === row.adapterKind
      ? kind
      : t('slotsScreen.list.adapterName', { kind, name: row.adapterName });
  };

  const lastTest = (row: SlotStatus) => {
    const sent = sentAt[row.slot];
    if (!sent) return null;
    const clock = `${String(sent.getHours()).padStart(2, '0')}:${String(sent.getMinutes()).padStart(2, '0')}`;
    return t('slotsScreen.list.testedAt', { time: formatTime(clock) });
  };

  const columns: TableColumn<SlotStatus>[] = [
    {
      id: 'slot',
      header: t('slotsScreen.list.slot'),
      cell: slotWords,
      rowHeader: true,
    },
    {
      id: 'adapter',
      header: t('slotsScreen.list.adapter'),
      cell: adapterWords,
    },
    {
      id: 'status',
      header: t('slotsScreen.list.status'),
      cell: row =>
        row.ready ? (
          <StatusBadge tone="success" label={t('slotsScreen.list.ready')} />
        ) : (
          <span className="pw-provider-slots__off">
            <StatusBadge tone="danger" label={t('slotsScreen.list.off')} />
            <Link
              to={setupLink(row.slot)}
              aria-label={t('slotsScreen.list.finishFor', {
                slot: slotWords(row),
              })}
            >
              {t('slotsScreen.list.finish')}
            </Link>
          </span>
        ),
    },
    {
      id: 'lastTest',
      header: t('slotsScreen.list.lastTest'),
      cell: lastTest,
    },
    {
      id: 'actions',
      header: t('slotsScreen.list.actions'),
      cell: row => (
        <span className="pw-provider-slots__actions">
          <ButtonLink
            to={setupLink(row.slot)}
            icon="chevron"
            iconPosition="end"
            label={t('slotsScreen.list.setUp')}
            aria-label={t('slotsScreen.list.setUpFor', {
              slot: slotWords(row),
            })}
          />
          <Button
            icon="publish"
            label={t('slotsScreen.list.test')}
            aria-label={t('slotsScreen.list.testFor', { slot: slotWords(row) })}
            busy={testing === row.slot}
            busyLabel={t('slotsScreen.list.testing')}
            disabled={testing !== null}
            onClick={() => void sendTest(row)}
          />
        </span>
      ),
    },
  ];

  const pages = pageCount(rows.length);

  return (
    <Page
      title={t('slotsScreen.list.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="link"
      intro={t('slotsScreen.list.intro')}
      actions={
        <ButtonLink
          to={SETUP_ROUTE}
          variant="go"
          icon="add"
          label={t('slotsScreen.list.add')}
        />
      }
    >
      <HowItWorks
        title={t('slotsScreen.how.title')}
        steps={[
          t('slotsScreen.how.setUp'),
          t('slotsScreen.how.pick'),
          t('slotsScreen.how.test'),
        ]}
      />
      {message && (
        <Notice
          tone={message.tone}
          role={message.tone === 'danger' ? 'alert' : 'status'}
        >
          {message.text}
        </Notice>
      )}
      <Table
        caption={t('slotsScreen.list.caption', { count: rows.length })}
        columns={columns}
        rows={pageOf(rows, page)}
        rowKey={row => `${row.slot}|${row.adapterName ?? ''}`}
        state={state}
        emptyMessage={t('slotsScreen.list.empty')}
        emptyAction={
          <ButtonLink
            to={SETUP_ROUTE}
            icon="add"
            label={t('slotsScreen.list.emptyAction')}
          />
        }
        onRetry={retry}
      />
      {pages > 1 && (
        <nav
          className="pw-provider-slots__pager"
          aria-label={t('slotsScreen.list.pager')}
        >
          <Button
            icon="back"
            label={t('slotsScreen.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('slotsScreen.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('slotsScreen.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
