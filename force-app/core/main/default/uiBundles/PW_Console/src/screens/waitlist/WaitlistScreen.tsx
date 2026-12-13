import { useEffect, useMemo, useState } from 'react';
import type { ConsoleClient, WaitlistEntry } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import { errorKey, moved, sortLine, WAITLIST_PAGE_SIZE } from './waitlist';
import './waitlist.css';

/** The answer for one request; a request with no answer yet shows as loading. */
type Loaded =
  | { kind: 'loading' }
  | { kind: 'failed'; request: string; messageKey: MessageKey }
  | { kind: 'ready'; request: string; rows: WaitlistEntry[] };

/** What the last action said: words to show and how to show them. */
type Said = { tone: 'success' | 'warning' | 'danger'; text: string } | null;

/** A row button to focus after the list redraws, so keyboard users stay put. */
type FocusTarget = { assignmentId: string; action: 'up' | 'down' } | null;

export interface WaitlistScreenProps {
  client: ConsoleClient;
  /** The shift to show, from the address (#/shifts/waitlist?shift=<Id>). */
  shiftId: string | null;
}

/** The line for one full shift (listWaitlist), with move up or down and promote. */
export function WaitlistScreen({ client, shiftId }: WaitlistScreenProps) {
  const { t } = useI18n();
  if (!shiftId) {
    return (
      <Page title={t('waitlist.title')} intro={t('waitlist.intro')}>
        <Notice tone="info">
          <p>{t('waitlist.noShift')}</p>
        </Notice>
        <ButtonLink
          to="/calendar"
          icon="calendar"
          label={t('waitlist.toCalendar')}
        />
      </Page>
    );
  }
  return <Line client={client} shiftId={shiftId} />;
}

function Line({ client, shiftId }: { client: ConsoleClient; shiftId: string }) {
  const i18n = useI18n();
  const { t } = i18n;
  const [answer, setAnswer] = useState<Loaded>({ kind: 'loading' });
  const [version, setVersion] = useState(0);
  const [page, setPage] = useState(0);
  const [said, setSaid] = useState<Said>(null);
  const [working, setWorking] = useState<string | null>(null);
  const [focus, setFocus] = useState<FocusTarget>(null);

  const request = `${shiftId}#${version}`;
  useEffect(() => {
    let active = true;
    client.waitlist
      .listWaitlist({ shiftId })
      .then(rows => {
        if (active) setAnswer({ kind: 'ready', request, rows: sortLine(rows) });
      })
      .catch((error: unknown) => {
        if (active) {
          setAnswer({ kind: 'failed', request, messageKey: errorKey(error) });
        }
      });
    return () => {
      active = false;
    };
  }, [client, shiftId, request]);
  const loaded = useMemo<Loaded>(
    () =>
      answer.kind !== 'loading' && answer.request === request
        ? answer
        : { kind: 'loading' },
    [answer, request]
  );
  const rows = useMemo(
    () => (loaded.kind === 'ready' ? loaded.rows : []),
    [loaded]
  );

  useEffect(() => {
    if (!focus) return;
    const wanted = document.querySelector<HTMLButtonElement>(
      `[data-pw-row="${focus.assignmentId}"][data-pw-move="${focus.action}"]`
    );
    const other = document.querySelector<HTMLButtonElement>(
      `[data-pw-row="${focus.assignmentId}"][data-pw-move]:not([disabled])`
    );
    (wanted && !wanted.disabled ? wanted : other)?.focus();
  }, [focus, rows, page]);

  const move = async (row: WaitlistEntry, action: 'up' | 'down') => {
    const order = moved(rows, row.assignmentId, action === 'up' ? -1 : 1);
    if (!order || working) return;
    setWorking(row.assignmentId);
    setSaid(null);
    try {
      const saved = sortLine(
        await client.waitlist.reorderWaitlist({
          shiftId,
          orderedAssignmentIds: order,
        })
      );
      const at = saved.findIndex(e => e.assignmentId === row.assignmentId);
      setAnswer({ kind: 'ready', request, rows: saved });
      if (at >= 0) setPage(Math.floor(at / WAITLIST_PAGE_SIZE));
      setFocus({ assignmentId: row.assignmentId, action });
      setSaid({
        tone: 'success',
        text: t('waitlist.moved', {
          person: row.contactName,
          position: saved[at]?.position ?? at + 1,
        }),
      });
    } catch (error) {
      const key = errorKey(error);
      setSaid({ tone: 'danger', text: t(key) });
      if (key === 'waitlist.error.orderMismatch') setVersion(v => v + 1);
    } finally {
      setWorking(null);
    }
  };

  const promote = async (row: WaitlistEntry) => {
    if (working) return;
    setWorking(row.assignmentId);
    setSaid(null);
    try {
      const results = await client.waitlist.promoteManually({
        assignmentIds: [row.assignmentId],
      });
      const placed = results.some(r =>
        r.promotedAssignmentIds.includes(row.assignmentId)
      );
      setSaid(
        placed
          ? {
              tone: 'success',
              text: t('waitlist.promoted', { person: row.contactName }),
            }
          : {
              tone: 'warning',
              text: t('waitlist.skipped', { person: row.contactName }),
            }
      );
      setVersion(v => v + 1);
    } catch (error) {
      setSaid({ tone: 'danger', text: t(errorKey(error)) });
    } finally {
      setWorking(null);
    }
  };

  const pages = Math.max(1, Math.ceil(rows.length / WAITLIST_PAGE_SIZE));
  const shownPage = Math.min(page, pages - 1);
  const shown = rows.slice(
    shownPage * WAITLIST_PAGE_SIZE,
    (shownPage + 1) * WAITLIST_PAGE_SIZE
  );
  const last = rows[rows.length - 1]?.assignmentId;
  const firstId = rows[0]?.assignmentId;

  const columns: TableColumn<WaitlistEntry>[] = [
    {
      id: 'position',
      header: t('waitlist.column.position'),
      cell: row => row.position,
    },
    {
      id: 'person',
      header: t('waitlist.column.person'),
      rowHeader: true,
      cell: row => row.contactName,
    },
    {
      id: 'requested',
      header: t('waitlist.column.requested'),
      cell: row => i18n.formatDate(new Date(row.requestedAt), 'long'),
    },
    {
      id: 'eligible',
      header: t('waitlist.column.eligible'),
      cell: row =>
        row.stillEligible ? (
          <StatusBadge tone="success" label={t('waitlist.eligible.yes')} />
        ) : (
          <StatusBadge tone="warning" label={t('waitlist.eligible.no')} />
        ),
    },
    {
      id: 'move',
      header: t('waitlist.column.move'),
      cell: row => (
        <span className="pw-waitlist__move">
          <Button
            className="pw-waitlist__up"
            icon="next"
            label={t('waitlist.action.up')}
            aria-label={t('waitlist.row.up', { person: row.contactName })}
            data-pw-row={row.assignmentId}
            data-pw-move="up"
            disabled={row.assignmentId === firstId}
            busy={working === row.assignmentId}
            onClick={() => void move(row, 'up')}
          />
          <Button
            className="pw-waitlist__down"
            icon="next"
            label={t('waitlist.action.down')}
            aria-label={t('waitlist.row.down', { person: row.contactName })}
            data-pw-row={row.assignmentId}
            data-pw-move="down"
            disabled={row.assignmentId === last}
            busy={working === row.assignmentId}
            onClick={() => void move(row, 'down')}
          />
        </span>
      ),
    },
    {
      id: 'promote',
      header: t('waitlist.column.promote'),
      cell: row => (
        <Button
          icon="check"
          label={t('waitlist.action.promote')}
          aria-label={t('waitlist.row.promote', { person: row.contactName })}
          busy={working === row.assignmentId}
          busyLabel={t('waitlist.action.saving')}
          onClick={() => void promote(row)}
        />
      ),
    },
  ];

  return (
    <Page
      title={t('waitlist.title')}
      intro={t('waitlist.intro')}
      actions={
        <ButtonLink
          to={`/shifts/roster?shift=${encodeURIComponent(shiftId)}`}
          icon="people"
          label={t('waitlist.toRoster')}
        />
      }
    >
      {said && (
        <Notice
          tone={said.tone}
          role={said.tone === 'danger' ? 'alert' : 'status'}
        >
          <p>{said.text}</p>
        </Notice>
      )}
      <Table
        caption={t('waitlist.caption')}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        state={
          loaded.kind === 'loading'
            ? 'loading'
            : loaded.kind === 'failed'
              ? 'error'
              : 'ready'
        }
        errorMessage={
          loaded.kind === 'failed' ? t(loaded.messageKey) : undefined
        }
        onRetry={() => setVersion(v => v + 1)}
        emptyMessage={t('waitlist.empty')}
      />
      {pages > 1 && (
        <nav
          className="pw-waitlist__bar"
          aria-label={t('waitlist.page', { page: shownPage + 1, pages })}
        >
          <Button
            icon="back"
            label={t('waitlist.page.previous')}
            disabled={shownPage === 0}
            onClick={() => setPage(shownPage - 1)}
          />
          <span>{t('waitlist.page', { page: shownPage + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('waitlist.page.next')}
            disabled={shownPage + 1 >= pages}
            onClick={() => setPage(shownPage + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
