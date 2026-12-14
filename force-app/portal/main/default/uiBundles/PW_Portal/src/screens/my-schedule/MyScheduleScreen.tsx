import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate } from 'react-router';
import type {
  AssignmentView,
  ComplianceSummary,
  PortalClient,
} from '@/api/generated';
import { usePortalClient, useSessionStore } from '@/api/ApiProvider';
import { SIGN_IN_PATH, useSession } from '@/portal/session';
import { useI18n } from '@/i18n';
import {
  Button,
  Heading,
  Notice,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import { CalendarBox, CancelBox, Todos, type Load } from './ScheduleParts';
import {
  blocksServing,
  canCancel,
  inStartOrder,
  messageFor,
  onePage,
  pagesFor,
  sessionEnded,
  statusOf,
  todosOf,
  upcomingRange,
  whenText,
  type Todo,
} from './schedule';
import './my-schedule.css';

export interface MyScheduleProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Clears the stored session after an answer says it is gone. */
  onSessionExpired: () => void;
}

/** Props the portal fills in when a test leaves them out. */
export type MyScheduleScreenProps = Partial<MyScheduleProps>;

/** {{site}}/#/schedule in the portal, wired to the portal's client and this tab's session. */
export function MyScheduleScreen(props: MyScheduleScreenProps) {
  const { client, signedIn, onSignIn, onSessionExpired } = props;
  if (client && signedIn !== undefined && onSignIn && onSessionExpired) {
    return (
      <MySchedule
        client={client}
        signedIn={signedIn}
        onSignIn={onSignIn}
        onSessionExpired={onSessionExpired}
      />
    );
  }
  return <PortalMySchedule {...props} />;
}

function PortalMySchedule(overrides: MyScheduleScreenProps) {
  const portalClient = usePortalClient();
  const store = useSessionStore();
  const session = useSession(store);
  const navigate = useNavigate();
  const toSignIn = useCallback(
    () => void navigate(SIGN_IN_PATH, { replace: true }),
    [navigate]
  );
  const forget = useCallback(() => store.clear(), [store]);
  return (
    <MySchedule
      client={overrides.client ?? portalClient}
      signedIn={overrides.signedIn ?? session !== null}
      onSignIn={overrides.onSignIn ?? toSignIn}
      onSessionExpired={overrides.onSessionExpired ?? forget}
    />
  );
}

/** My schedule: the person's upcoming shifts, their to-dos, cancelling, and the calendar link. */
export function MySchedule({
  client,
  signedIn,
  onSignIn,
  onSessionExpired,
}: MyScheduleProps) {
  const { t, locale } = useI18n();
  const [rows, setRows] = useState<Load<AssignmentView[]>>({
    state: 'loading',
  });
  const [summary, setSummary] = useState<Load<ComplianceSummary>>({
    state: 'loading',
  });
  const [page, setPage] = useState(1);
  const [cancelling, setCancelling] = useState<AssignmentView | null>(null);
  const [cancelled, setCancelled] = useState<string | null>(null);
  const [signedOut, setSignedOut] = useState(!signedIn);
  const [expired, setExpired] = useState(false);
  const [reload, setReload] = useState(0);

  const endSession = useCallback(() => {
    setSignedOut(true);
    setExpired(true);
    onSessionExpired();
  }, [onSessionExpired]);

  useEffect(() => {
    if (!signedIn) onSignIn();
  }, [signedIn, onSignIn]);

  useEffect(() => {
    if (!signedIn) return undefined;
    let live = true;
    const failed = (caught: unknown) => {
      if (sessionEnded(caught)) endSession();
      return messageFor(caught);
    };
    client.assignment
      .listMySchedule({ range: upcomingRange() })
      .then(value => live && setRows({ state: 'ready', value }))
      .catch((caught: unknown) => {
        if (live) setRows({ state: 'failed', key: failed(caught) });
      });
    client.eligibility
      .getMyComplianceSummary()
      .then(value => live && setSummary({ state: 'ready', value }))
      .catch((caught: unknown) => {
        if (live) setSummary({ state: 'failed', key: failed(caught) });
      });
    return () => {
      live = false;
    };
  }, [client, signedIn, endSession, reload]);

  const sorted = useMemo(
    () => (rows.state === 'ready' ? inStartOrder(rows.value) : []),
    [rows]
  );
  const todos: Load<Todo[]> =
    summary.state === 'ready'
      ? { state: 'ready', value: todosOf(summary.value) }
      : summary;
  const missing = blocksServing(
    summary.state === 'ready' ? summary.value : null
  );
  const pages = pagesFor(sorted.length);
  const shown = onePage(sorted, Math.min(page, pages));

  if (signedOut) {
    return (
      <div className="pw-schedule">
        <Heading level={1}>{t('mySchedule.title')}</Heading>
        {expired && (
          <Notice tone="danger" role="alert">
            {t('shared.error.notAuthorized')}
          </Notice>
        )}
        <Notice tone="info">{t('mySchedule.signIn.needed')}</Notice>
        <Button
          variant="go"
          icon="next"
          label={t('mySchedule.signIn.action')}
          onClick={onSignIn}
        />
      </div>
    );
  }

  const columns: TableColumn<AssignmentView>[] = [
    {
      id: 'shift',
      header: t('mySchedule.column.shift'),
      rowHeader: true,
      cell: row => row.roleName,
    },
    {
      id: 'when',
      header: t('mySchedule.column.when'),
      cell: row => whenText(row, locale),
    },
    {
      id: 'where',
      header: t('mySchedule.column.where'),
      cell: row => row.locationName ?? t('mySchedule.place.none'),
    },
    {
      id: 'status',
      header: t('mySchedule.column.status'),
      cell: row => {
        const status = statusOf(row);
        return (
          <span className="pw-schedule__status">
            <StatusBadge tone={status.tone} label={t(status.key)} />
            {missing && row.status === 'Confirmed' && (
              <StatusBadge tone="danger" label={t('mySchedule.missing')} />
            )}
          </span>
        );
      },
    },
    {
      id: 'actions',
      header: t('mySchedule.column.actions'),
      cell: row =>
        canCancel(row) ? (
          <Button
            icon="close"
            label={t('mySchedule.cancel.action')}
            aria-label={t('mySchedule.cancel.actionFor', {
              shift: row.roleName,
            })}
            onClick={() => {
              setCancelled(null);
              setCancelling(row);
            }}
          />
        ) : null,
    },
  ];

  return (
    <div className="pw-schedule">
      <Heading level={1}>{t('mySchedule.title')}</Heading>
      <p>{t('mySchedule.intro')}</p>
      {cancelled && (
        <Notice tone="success" role="status">
          {t('mySchedule.cancel.done', { shift: cancelled })}
        </Notice>
      )}
      <Todos todos={todos} />
      <Table
        caption={t('mySchedule.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        state={
          rows.state === 'ready'
            ? 'ready'
            : rows.state === 'loading'
              ? 'loading'
              : 'error'
        }
        emptyMessage={t('mySchedule.list.empty')}
        errorMessage={rows.state === 'failed' ? t(rows.key) : undefined}
        onRetry={() => {
          setRows({ state: 'loading' });
          setSummary({ state: 'loading' });
          setReload(count => count + 1);
        }}
      />
      {pages > 1 && (
        <nav
          aria-label={t('mySchedule.page.label')}
          className="pw-schedule__pages"
        >
          <Button
            icon="back"
            label={t('mySchedule.page.previous')}
            disabled={page <= 1}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('mySchedule.page.status', {
              page: Math.min(page, pages),
              pages,
            })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('mySchedule.page.next')}
            disabled={page >= pages}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      <CalendarBox client={client} onSignedOut={endSession} />
      <CancelBox
        client={client}
        row={cancelling}
        onClose={() => setCancelling(null)}
        onSignedOut={endSession}
        onCancelled={row => {
          setCancelling(null);
          setCancelled(row.roleName);
          if (rows.state === 'ready') {
            setRows({
              state: 'ready',
              value: rows.value.filter(
                kept => kept.assignmentId !== row.assignmentId
              ),
            });
          }
        }}
      />
    </div>
  );
}
