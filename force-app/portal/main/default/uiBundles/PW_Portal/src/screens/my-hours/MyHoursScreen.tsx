import { useCallback, useEffect, useMemo, useState } from 'react';
import type { HoursTotals, PortalClient, TimeEntryView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  Heading,
  Notice,
  StatTile,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import { AddHoursForm } from './AddHoursForm';
import {
  failureKey,
  isSignedOut,
  newestFirst,
  pageCount,
  pageOf,
  STATUS,
  thisYear,
} from './myHours';
import './myHours.css';

export interface MyHoursScreenProps {
  /** The generated portal client, on the mock or the fetch transport. */
  client: PortalClient;
  /** True when the portal holds a session for this tab. */
  signedIn: boolean;
  /** Goes to the Sign in page. */
  onSignIn: () => void;
  /** Clears the stored session after an answer says it is gone (a 401). */
  onSessionExpired: () => void;
  /** For tests; defaults to now. */
  today?: Date;
}

type Loaded =
  | { state: 'loading' }
  | { state: 'ready'; totals: HoursTotals; lines: TimeEntryView[] }
  | { state: 'failed'; key: MessageKey };

/** {{site}}/#/hours: my totals, each hours line and its status, and Add hours. */
export function MyHoursScreen({
  client,
  signedIn,
  onSignIn,
  onSessionExpired,
  today: givenToday,
}: MyHoursScreenProps) {
  const i18n = useI18n();
  const { t } = i18n;
  const [today] = useState(() => givenToday ?? new Date());
  const [loaded, setLoaded] = useState<Loaded>({ state: 'loading' });
  const [signedOut, setSignedOut] = useState(!signedIn);
  const [adding, setAdding] = useState(false);
  const [sent, setSent] = useState(false);
  const [page, setPage] = useState(1);
  const [reload, setReload] = useState(0);

  const endSession = useCallback(() => {
    setSignedOut(true);
    onSessionExpired();
  }, [onSessionExpired]);

  useEffect(() => {
    if (!signedIn) onSignIn();
  }, [signedIn, onSignIn]);

  useEffect(() => {
    if (!signedIn) return undefined;
    let live = true;
    Promise.all([
      client.hours.getMyHoursTotals(),
      client.hours.listMyHours({ range: thisYear(today) }),
    ])
      .then(([totals, lines]) => {
        if (live) setLoaded({ state: 'ready', totals, lines });
      })
      .catch((error: unknown) => {
        if (!live) return;
        if (isSignedOut(error)) endSession();
        setLoaded({ state: 'failed', key: failureKey(error) });
      });
    return () => {
      live = false;
    };
  }, [client, signedIn, today, endSession, reload]);

  const lines = useMemo(
    () => (loaded.state === 'ready' ? newestFirst(loaded.lines) : []),
    [loaded]
  );
  const pages = pageCount(lines.length);
  const current = Math.min(page, pages);

  const columns: TableColumn<TimeEntryView>[] = [
    {
      id: 'date',
      header: t('hours.mine.col.date'),
      rowHeader: true,
      cell: line => i18n.formatDate(line.workDate),
    },
    {
      id: 'work',
      header: t('hours.mine.col.work'),
      cell: line =>
        line.programName ??
        line.description ??
        t(
          line.source === 'Shift'
            ? 'hours.mine.source.shift'
            : 'hours.mine.source.other'
        ),
    },
    {
      id: 'hours',
      header: t('hours.mine.col.hours'),
      align: 'end',
      cell: line => i18n.formatNumber(line.hours),
    },
    {
      id: 'status',
      header: t('hours.mine.col.status'),
      cell: line => (
        <StatusBadge
          tone={STATUS[line.status].tone}
          label={t(STATUS[line.status].key)}
        />
      ),
    },
  ];

  if (signedOut) {
    return (
      <main id="pw-main" className="pw-my-hours">
        <Heading level={1}>{t('hours.mine.title')}</Heading>
        {loaded.state === 'failed' && (
          <Notice tone="danger" role="alert">
            {t(loaded.key)}
          </Notice>
        )}
        <Notice tone="info">{t('hours.mine.signIn.needed')}</Notice>
        <Button
          variant="go"
          icon="next"
          label={t('hours.mine.signIn.go')}
          onClick={onSignIn}
        />
      </main>
    );
  }

  return (
    <main id="pw-main" className="pw-my-hours">
      <Heading level={1}>{t('hours.mine.title')}</Heading>
      {loaded.state === 'loading' && (
        <p role="status" className="pw-muted">
          {t('hours.mine.loading')}
        </p>
      )}
      {loaded.state === 'failed' && (
        <Notice tone="danger" role="alert">
          {t(loaded.key)}
          <Button
            icon="retry"
            label={t('common.action.retry')}
            onClick={() => setReload(n => n + 1)}
          />
        </Notice>
      )}
      {loaded.state === 'ready' && (
        <>
          <section aria-labelledby="pw-my-hours-totals">
            <Heading level={2} id="pw-my-hours-totals">
              {t('hours.mine.totals')}
            </Heading>
            <div className="pw-my-hours__totals">
              <StatTile
                label={t('hours.mine.thisYear')}
                value={i18n.formatNumber(loaded.totals.hoursThisYear)}
                icon="clock"
              />
              <StatTile
                label={t('hours.mine.allTime')}
                value={i18n.formatNumber(loaded.totals.lifetimeHours)}
                icon="celebrate"
              />
              <StatTile
                label={t('hours.mine.shifts')}
                value={i18n.formatNumber(loaded.totals.shiftsCompleted)}
                icon="calendar"
              />
            </div>
            <p className="pw-muted">{t('hours.mine.totalsNote')}</p>
          </section>

          {sent && (
            <Notice tone="success" role="status">
              {t('hours.mine.add.sent')}
            </Notice>
          )}
          {adding ? (
            <AddHoursForm
              client={client}
              today={today}
              onCancel={() => setAdding(false)}
              onSignedOut={endSession}
              onSent={line => {
                setLoaded(current =>
                  current.state === 'ready'
                    ? { ...current, lines: [line, ...current.lines] }
                    : current
                );
                setAdding(false);
                setSent(true);
                setPage(1);
              }}
            />
          ) : (
            <Button
              variant="go"
              icon="add"
              label={t('hours.mine.add')}
              onClick={() => {
                setSent(false);
                setAdding(true);
              }}
            />
          )}

          <Table
            caption={t('hours.mine.list')}
            columns={columns}
            rows={pageOf(lines, current)}
            rowKey={line => line.recordId}
            emptyMessage={t('hours.mine.empty')}
          />
          {pages > 1 && (
            <nav
              className="pw-my-hours__pages"
              aria-label={t('hours.mine.pages')}
            >
              <Button
                icon="back"
                label={t('hours.mine.pagePrevious')}
                disabled={current <= 1}
                onClick={() => setPage(current - 1)}
              />
              <span>
                {t('hours.mine.pageStatus', { page: current, pages })}
              </span>
              <Button
                icon="next"
                iconPosition="end"
                label={t('hours.mine.pageNext')}
                disabled={current >= pages}
                onClick={() => setPage(current + 1)}
              />
            </nav>
          )}
        </>
      )}
    </main>
  );
}
