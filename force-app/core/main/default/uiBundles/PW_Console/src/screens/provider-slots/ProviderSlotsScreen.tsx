import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import type { ConsoleClient, SlotStatus } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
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
 * Providers (#/provider-slots): each slot, its adapter, Ready or Off, and when
 * it was last tested, with Set up and Send a test.
 */
export function ProviderSlotsScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t, formatDate, formatTime } = i18n;
  const [rows, setRows] = useState<SlotStatus[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(0);
  const [testing, setTesting] = useState<string | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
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
    if (!row.lastTestAt) return t('slotsScreen.list.notTested');
    const at = new Date(row.lastTestAt);
    const time = `${String(at.getHours()).padStart(2, '0')}:${String(
      at.getMinutes()
    ).padStart(2, '0')}`;
    return t('slotsScreen.list.testedAt', {
      date: formatDate(at),
      time: formatTime(time),
    });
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
            <Link to={setupLink(row.slot)}>
              {t('slotsScreen.list.finish', { slot: slotWords(row) })}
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
            label={t('slotsScreen.list.setUp', { slot: slotWords(row) })}
          />
          <Button
            icon="publish"
            label={t('slotsScreen.list.test', { slot: slotWords(row) })}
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
      intro={t('slotsScreen.list.intro')}
    >
      {message && (
        <Notice
          tone={message.tone}
          role={message.tone === 'danger' ? 'alert' : 'status'}
        >
          {message.text}
        </Notice>
      )}
      <Table
        caption={t('slotsScreen.list.caption')}
        columns={columns}
        rows={pageOf(rows, page)}
        rowKey={row => `${row.slot}|${row.adapterName ?? ''}`}
        state={state}
        emptyMessage={t('slotsScreen.list.empty')}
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
