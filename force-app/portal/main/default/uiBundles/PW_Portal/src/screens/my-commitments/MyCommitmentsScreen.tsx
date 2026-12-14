import { useEffect, useState } from 'react';
import { usePortalClient } from '@/api/ApiProvider';
import type { PlacementView, PortalClient } from '@/api/generated';
import { toIsoDate, useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import { LogHoursDialog } from './LogHoursDialog';
import {
  commitmentStatus,
  errorKey,
  PAGE_SIZE,
  sortCommitments,
} from './myCommitments';
import './my-commitments.css';

type List =
  | { state: 'loading' }
  | { state: 'ready'; rows: PlacementView[] }
  | { state: 'failed'; key: MessageKey };

/** {{site}}/#/my-commitments in the portal, on the portal's client. */
export function MyCommitmentsScreen({ client }: { client?: PortalClient }) {
  const portalClient = usePortalClient();
  return <MyCommitments client={client ?? portalClient} />;
}

/** My roles: the person's ongoing roles, and Log hours on each open one. */
export function MyCommitments({
  client,
  today = () => new Date(),
}: {
  client: PortalClient;
  today?: () => Date;
}) {
  const { t, formatDate, formatNumber } = useI18n();
  const [day] = useState(() => toIsoDate(today()));
  const [list, setList] = useState<List>({ state: 'loading' });
  const [reload, setReload] = useState(0);
  const [page, setPage] = useState(0);
  const [logging, setLogging] = useState<PlacementView | null>(null);
  const [thanks, setThanks] = useState('');

  useEffect(() => {
    let live = true;
    client.placements.listMyCommitments().then(
      rows => live && setList({ state: 'ready', rows: sortCommitments(rows) }),
      (error: unknown) =>
        live && setList({ state: 'failed', key: errorKey(error) })
    );
    return () => {
      live = false;
    };
  }, [client, reload]);

  const again = () => {
    setList({ state: 'loading' });
    setReload(n => n + 1);
  };

  const rows = list.state === 'ready' ? list.rows : [];
  const pages = Math.max(1, Math.ceil(rows.length / PAGE_SIZE));
  const shown = rows.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);

  const columns: TableColumn<PlacementView>[] = [
    {
      id: 'role',
      header: t('myCommitments.role'),
      cell: c => c.roleName,
      rowHeader: true,
    },
    {
      id: 'schedule',
      header: t('myCommitments.schedule'),
      cell: c => c.scheduleText,
    },
    {
      id: 'dates',
      header: t('myCommitments.dates'),
      cell: c =>
        c.endDate
          ? t('myCommitments.fromTo', {
              start: formatDate(c.startDate),
              end: formatDate(c.endDate),
            })
          : t('myCommitments.from', { start: formatDate(c.startDate) }),
    },
    {
      id: 'status',
      header: t('myCommitments.statusHeader'),
      cell: c => {
        const status = commitmentStatus(c.status);
        return <StatusBadge tone={status.tone} label={t(status.key)} />;
      },
    },
    {
      id: 'hours',
      header: t('myCommitments.hours'),
      cell: c => formatNumber(c.hoursThisTerm),
      align: 'end',
    },
    {
      id: 'log',
      header: t('myCommitments.log'),
      cell: c =>
        commitmentStatus(c.status).open ? (
          <Button
            icon="clock"
            label={t('myCommitments.log')}
            aria-label={t('myCommitments.logFor', { role: c.roleName })}
            onClick={() => setLogging(c)}
          />
        ) : (
          t('myCommitments.closed')
        ),
    },
  ];

  return (
    <Page
      title={t('myCommitments.menu')}
      eyebrow={t('myCommitments.eyebrow')}
      icon="repeat"
      intro={t('myCommitments.intro')}
    >
      <div role="status">
        {thanks && (
          <Notice tone="success">
            <p>{thanks}</p>
          </Notice>
        )}
      </div>
      <Table
        caption={t('myCommitments.caption', { count: rows.length })}
        columns={columns}
        rows={shown}
        rowKey={c => c.placementId}
        state={list.state === 'failed' ? 'error' : list.state}
        emptyMessage={t('myCommitments.empty')}
        emptyAction={
          <ButtonLink
            to="/shifts"
            icon="calendar"
            label={t('myCommitments.emptyAction')}
          />
        }
        errorMessage={list.state === 'failed' ? t(list.key) : undefined}
        onRetry={again}
      />
      {pages > 1 && (
        <nav
          className="pw-my-commitments__pager"
          aria-label={t('myCommitments.pager')}
        >
          <Button
            icon="back"
            label={t('myCommitments.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span>{t('myCommitments.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('myCommitments.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      {logging && (
        <LogHoursDialog
          client={client}
          commitment={logging}
          today={day}
          onClose={() => setLogging(null)}
          onLogged={entry => {
            setLogging(null);
            setThanks(
              t('myCommitments.thanks', {
                name: logging.contactName,
                hours: formatNumber(entry.hours),
                date: formatDate(entry.workDate),
              })
            );
            again();
          }}
        />
      )}
    </Page>
  );
}
