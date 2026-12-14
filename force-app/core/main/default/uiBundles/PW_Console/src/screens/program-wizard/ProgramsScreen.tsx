import { useEffect, useState } from 'react';
import type { ConsoleClient, ProgramView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  StatusBadge,
  Table,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { NEW_PROGRAM_ROUTE } from './programWizard';
import './programs.css';

export const PROGRAMS_PAGE_SIZE = 25;

const STATUS: Record<
  ProgramView['status'],
  { key: MessageKey; tone: StatusTone }
> = {
  Draft: { key: 'programs.status.draft', tone: 'info' },
  Active: { key: 'programs.status.active', tone: 'success' },
  Paused: { key: 'programs.status.paused', tone: 'warning' },
  Closed: { key: 'programs.status.closed', tone: 'info' },
};

/** Programs (#/programs): every program by name, a page at a time. */
export function ProgramsScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const [rows, setRows] = useState<ProgramView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);

  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let active = true;
    client.shiftGeneration.listPrograms({}).then(
      found => {
        if (!active) return;
        setRows(
          [...found].sort((a, b) =>
            a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
          )
        );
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

  const pages = Math.max(1, Math.ceil(rows.length / PROGRAMS_PAGE_SIZE));
  const shown = rows.slice(
    page * PROGRAMS_PAGE_SIZE,
    (page + 1) * PROGRAMS_PAGE_SIZE
  );
  const columns: TableColumn<ProgramView>[] = [
    {
      id: 'name',
      header: t('programs.list.name'),
      cell: p => p.name,
      rowHeader: true,
    },
    {
      id: 'status',
      header: t('programs.list.status'),
      cell: p => (
        <StatusBadge
          tone={STATUS[p.status].tone}
          label={t(STATUS[p.status].key)}
        />
      ),
    },
    {
      id: 'roles',
      header: t('programs.list.roles'),
      cell: p => formatNumber(p.roleCount),
      align: 'end',
    },
    {
      id: 'shifts',
      header: t('programs.list.shifts'),
      cell: p => formatNumber(p.upcomingShifts),
      align: 'end',
    },
  ];
  const newProgram = (
    <ButtonLink
      variant="go"
      to={NEW_PROGRAM_ROUTE}
      icon="add"
      label={t('programs.list.new')}
    />
  );

  return (
    <Page
      title={t('programs.list.title')}
      intro={t('programs.list.intro')}
      actions={newProgram}
    >
      <Table
        caption={t('programs.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={p => p.programId}
        state={state}
        emptyMessage={t('programs.list.empty')}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav
          className="pw-programs-pager"
          aria-label={t('programs.list.caption')}
        >
          <Button
            icon="back"
            label={t('programs.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('programs.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('programs.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
