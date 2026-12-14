import { useEffect, useState } from 'react';
import type { ConsoleClient, WaiverTemplateView } from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { NEW_WAIVER_ROUTE, WAIVER_WIZARD_HELP } from './waiverWizard';
import './waivers.css';

export const WAIVERS_PAGE_SIZE = 25;

const STATUS: Record<
  WaiverTemplateView['status'],
  { tone: StatusTone; key: MessageKey }
> = {
  Active: { tone: 'success', key: 'waivers.list.status.active' },
  Draft: { tone: 'info', key: 'waivers.list.status.draft' },
  Retired: { tone: 'warning', key: 'waivers.list.status.retired' },
};

/** By name, then newest version first. */
export function sortVersions(rows: WaiverTemplateView[]): WaiverTemplateView[] {
  return [...rows].sort(
    (a, b) =>
      a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }) ||
      b.version - a.version
  );
}

/** Waivers (#/waivers): every waiver version, its status, and who signed it. */
export function WaiversScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber, formatDate } = useI18n();
  const [rows, setRows] = useState<WaiverTemplateView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  usePageHelp(WAIVER_WIZARD_HELP);

  useEffect(() => {
    let active = true;
    client.waiver.listTemplates().then(
      found => {
        if (!active) return;
        setRows(sortVersions(found));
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

  const pages = Math.max(1, Math.ceil(rows.length / WAIVERS_PAGE_SIZE));
  const shown = rows.slice(
    page * WAIVERS_PAGE_SIZE,
    (page + 1) * WAIVERS_PAGE_SIZE
  );
  const columns: TableColumn<WaiverTemplateView>[] = [
    {
      id: 'name',
      header: t('waivers.list.name'),
      cell: v => v.name,
      rowHeader: true,
    },
    {
      id: 'version',
      header: t('waivers.list.version'),
      cell: v => formatNumber(v.version),
      align: 'end',
    },
    {
      id: 'status',
      header: t('waivers.list.status'),
      cell: v => (
        <StatusBadge
          tone={STATUS[v.status].tone}
          label={t(STATUS[v.status].key)}
        />
      ),
    },
    {
      id: 'since',
      header: t('waivers.list.since'),
      cell: v => (v.activeSince ? formatDate(v.activeSince) : ''),
    },
    {
      id: 'signed',
      header: t('waivers.list.signed'),
      cell: v => formatNumber(v.acceptedCount),
      align: 'end',
    },
    {
      id: 'actions',
      header: t('waivers.list.actions'),
      cell: v =>
        v.status === 'Retired' ? null : (
          <ButtonLink
            to={`${NEW_WAIVER_ROUTE}?template=${encodeURIComponent(v.templateId)}`}
            icon={v.status === 'Draft' ? 'draft' : 'add'}
            label={t(
              v.status === 'Draft'
                ? 'waivers.list.finish'
                : 'waivers.list.newVersion'
            )}
            aria-label={t(
              v.status === 'Draft'
                ? 'waivers.list.finishFor'
                : 'waivers.list.newVersionFor',
              { name: v.name }
            )}
          />
        ),
      align: 'end',
    },
  ];
  const newWaiver = (
    <ButtonLink
      variant="go"
      to={NEW_WAIVER_ROUTE}
      icon="add"
      label={t('waivers.list.new')}
    />
  );

  return (
    <Page
      title={t('waivers.list.title')}
      eyebrow={t('console.menu.section.people')}
      icon="waiver"
      intro={t('waivers.list.intro')}
      actions={newWaiver}
    >
      <Table
        caption={t('waivers.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={v => v.templateId}
        state={state}
        emptyMessage={t('waivers.list.empty')}
        emptyAction={
          <ButtonLink
            to={NEW_WAIVER_ROUTE}
            icon="add"
            label={t('waivers.list.emptyAction')}
          />
        }
        errorMessage={t('waivers.list.error')}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav className="pw-waivers-pager" aria-label={t('waivers.list.pager')}>
          <Button
            icon="back"
            label={t('waivers.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('waivers.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('waivers.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
