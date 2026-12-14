import { useEffect, useState } from 'react';
import type {
  ConsoleClient,
  PlacementStatus,
  PlacementView,
} from '@/api/generated';
import { toIsoDate, useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  useToast,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { EndDialog } from './EndDialog';
import {
  NEW_PLACEMENT_ROUTE,
  PLACEMENTS_HELP,
  placementsErrorKey,
} from './placementWizard';
import './placements.css';

export const PLACEMENTS_PAGE_SIZE = 25;
/** An active placement that ends within this many days is flagged. */
export const ENDS_SOON_DAYS = 30;

type Show = 'current' | 'done' | 'all';

const SHOWS: Record<Show, { key: MessageKey; statuses: PlacementStatus[] }> = {
  current: {
    key: 'placements.list.showCurrent',
    statuses: ['Proposed', 'Active', 'Paused'],
  },
  done: { key: 'placements.list.showDone', statuses: ['Completed', 'Ended'] },
  all: {
    key: 'placements.list.showAll',
    statuses: ['Proposed', 'Active', 'Paused', 'Completed', 'Ended'],
  },
};

const STATUS: Record<PlacementStatus, { key: MessageKey; tone: StatusTone }> = {
  Proposed: { key: 'placements.status.proposed', tone: 'info' },
  Active: { key: 'placements.status.active', tone: 'success' },
  Paused: { key: 'placements.status.paused', tone: 'warning' },
  Completed: { key: 'placements.status.completed', tone: 'success' },
  Ended: { key: 'placements.status.ended', tone: 'info' },
};

const OPEN: PlacementStatus[] = ['Proposed', 'Active', 'Paused'];

function addDays(day: string, days: number): string {
  const [y, m, d] = day.split('-').map(Number);
  return toIsoDate(new Date(y ?? 0, (m ?? 1) - 1, (d ?? 1) + days));
}

/** True for an Active placement whose last day is within ENDS_SOON_DAYS. */
export function endsSoon(p: PlacementView, today: string): boolean {
  return (
    p.status === 'Active' &&
    !!p.endDate &&
    p.endDate >= today &&
    p.endDate <= addDays(today, ENDS_SOON_DAYS)
  );
}

const byPerson = (a: PlacementView, b: PlacementView) =>
  a.contactName.localeCompare(b.contactName, undefined, {
    sensitivity: 'base',
  }) || a.roleName.localeCompare(b.roleName);

/**
 * Placements (#/placements): ongoing roles, 25 a page, sorted by person, with
 * the ones that end in the next 30 days flagged. End opens the End box.
 */
export function PlacementsScreen({
  client,
  today = () => new Date(),
}: {
  client: ConsoleClient;
  today?: () => Date;
}) {
  const { t, formatDate, formatNumber } = useI18n();
  const toast = useToast();
  const [day] = useState(() => toIsoDate(today()));
  const [show, setShow] = useState<Show>('current');
  const [rows, setRows] = useState<PlacementView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [error, setError] = useState('');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  const [ending, setEnding] = useState<PlacementView | null>(null);
  usePageHelp(PLACEMENTS_HELP);

  useEffect(() => {
    let active = true;
    client.placements
      .listPlacements({
        filter: { statuses: SHOWS[show].statuses, roleIds: [] },
      })
      .then(
        found => {
          if (!active) return;
          setRows([...found].sort(byPerson));
          setState('ready');
        },
        failure => {
          if (!active) return;
          setError(t(placementsErrorKey(failure)));
          setState('error');
        }
      );
    return () => {
      active = false;
    };
  }, [client, show, attempt, t]);

  const reload = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const pages = Math.max(1, Math.ceil(rows.length / PLACEMENTS_PAGE_SIZE));
  const shown = rows.slice(
    page * PLACEMENTS_PAGE_SIZE,
    (page + 1) * PLACEMENTS_PAGE_SIZE
  );

  const columns: TableColumn<PlacementView>[] = [
    {
      id: 'person',
      header: t('placements.list.person'),
      cell: p => p.contactName,
      rowHeader: true,
    },
    { id: 'role', header: t('placements.list.role'), cell: p => p.roleName },
    {
      id: 'supervisor',
      header: t('placements.list.supervisor'),
      cell: p => p.supervisorName ?? t('placements.list.noSupervisor'),
    },
    {
      id: 'schedule',
      header: t('placements.list.schedule'),
      cell: p => p.scheduleText,
    },
    {
      id: 'term',
      header: t('placements.list.term'),
      cell: p =>
        p.endDate
          ? t('placements.list.fromTo', {
              start: formatDate(p.startDate),
              end: formatDate(p.endDate),
            })
          : t('placements.list.from', { start: formatDate(p.startDate) }),
    },
    {
      id: 'status',
      header: t('placements.list.status'),
      cell: p => (
        <span className="pw-placements-status">
          <StatusBadge
            tone={STATUS[p.status].tone}
            label={t(STATUS[p.status].key)}
          />
          {endsSoon(p, day) && (
            <StatusBadge tone="warning" label={t('placements.list.endsSoon')} />
          )}
        </span>
      ),
    },
    {
      id: 'hours',
      header: t('placements.list.hours'),
      cell: p => formatNumber(p.hoursThisTerm),
      align: 'end',
    },
    {
      id: 'end',
      header: t('placements.list.end'),
      cell: p =>
        OPEN.includes(p.status) && (
          <Button
            icon="stop"
            label={t('placements.list.endButton')}
            aria-label={t('placements.list.endFor', { name: p.contactName })}
            onClick={() => setEnding(p)}
          />
        ),
    },
  ];

  return (
    <Page
      title={t('placements.menu')}
      eyebrow={t('console.menu.section.people')}
      icon="repeat"
      intro={t('placements.intro')}
      actions={
        <ButtonLink
          variant="go"
          to={NEW_PLACEMENT_ROUTE}
          icon="add"
          label={t('placements.list.new')}
        />
      }
    >
      <div className="pw-placements-toolbar">
        <SelectField
          name="show"
          label={t('placements.list.show')}
          value={show}
          options={(Object.keys(SHOWS) as Show[]).map(value => ({
            value,
            label: t(SHOWS[value].key),
          }))}
          onChange={value => {
            setShow(value as Show);
            setPage(0);
            setState('loading');
          }}
        />
      </div>
      <Table
        caption={t('placements.list.caption', { count: rows.length })}
        columns={columns}
        rows={shown}
        rowKey={p => p.placementId}
        state={state}
        emptyMessage={t('placements.list.empty')}
        emptyAction={
          <ButtonLink
            to={NEW_PLACEMENT_ROUTE}
            icon="add"
            label={t('placements.list.emptyAction')}
          />
        }
        errorMessage={error}
        onRetry={reload}
      />
      {pages > 1 && (
        <nav
          className="pw-placements-pager"
          aria-label={t('placements.list.pager')}
        >
          <Button
            icon="back"
            label={t('placements.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span>{t('placements.list.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('placements.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      {ending && (
        <EndDialog
          client={client}
          placement={ending}
          today={day}
          onClose={() => setEnding(null)}
          onEnded={ended => {
            setEnding(null);
            toast.show({
              tone: 'success',
              message: t('placements.end.done', { name: ended.contactName }),
            });
            reload();
          }}
        />
      )}
    </Page>
  );
}
