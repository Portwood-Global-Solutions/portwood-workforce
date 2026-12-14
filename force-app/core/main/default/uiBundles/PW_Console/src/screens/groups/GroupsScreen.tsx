import { useEffect, useState } from 'react';
import type { ConsoleClient, GroupSort, GroupView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  HowItWorks,
  Page,
  SelectField,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  groupLink,
  GROUPS_HELP,
  GROUPS_PAGE_SIZE,
  kindKey,
  NEW_GROUP_ROUTE,
  SORTS,
} from './groups';
import './groups.css';

/** Groups (#/groups): every group, sorted by the service, a page at a time. */
export function GroupsScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const [sortBy, setSortBy] = useState<GroupSort>('Name');
  const [rows, setRows] = useState<GroupView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  usePageHelp(GROUPS_HELP);

  useEffect(() => {
    let active = true;
    client.groups.listGroups({ sortBy }).then(
      found => {
        if (!active) return;
        setRows(found);
        setPage(0);
        setState('ready');
      },
      () => active && setState('error')
    );
    return () => {
      active = false;
    };
  }, [client, sortBy, attempt]);

  const reload = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };
  const pages = Math.max(1, Math.ceil(rows.length / GROUPS_PAGE_SIZE));
  const shown = rows.slice(
    page * GROUPS_PAGE_SIZE,
    (page + 1) * GROUPS_PAGE_SIZE
  );

  const columns: TableColumn<GroupView>[] = [
    {
      id: 'name',
      header: t('groups.list.name'),
      cell: g => g.name,
      rowHeader: true,
    },
    {
      id: 'kind',
      header: t('groups.list.kind'),
      cell: g => t(kindKey(g.kind)),
    },
    {
      id: 'leader',
      header: t('groups.list.leader'),
      cell: g => g.leaderName || t('groups.list.noLeader'),
    },
    {
      id: 'people',
      header: t('groups.list.people'),
      cell: g => formatNumber(g.memberCount),
      align: 'end',
    },
    {
      id: 'hours',
      header: t('groups.list.hours'),
      cell: g => formatNumber(g.hoursThisYear),
      align: 'end',
    },
    {
      id: 'open',
      header: t('groups.list.open'),
      cell: g => (
        <ButtonLink
          to={groupLink(g.groupId)}
          icon="people"
          label={t('groups.list.open')}
          aria-label={t('groups.list.openFor', { name: g.name })}
        />
      ),
      align: 'end',
    },
  ];

  return (
    <Page
      title={t('groups.menu')}
      eyebrow={t('console.menu.section.people')}
      icon="people"
      intro={t('groups.intro')}
      actions={
        <ButtonLink
          to={NEW_GROUP_ROUTE}
          variant="go"
          icon="add"
          label={t('groups.list.new')}
        />
      }
    >
      <HowItWorks
        title={t('groups.how.title')}
        steps={[
          t('groups.how.step1'),
          t('groups.how.step2'),
          t('groups.how.step3'),
        ]}
      />
      <div className="pw-groups__toolbar">
        <SelectField
          name="sortBy"
          label={t('groups.list.sort')}
          required
          value={sortBy}
          onChange={value => {
            setState('loading');
            setSortBy(value as GroupSort);
          }}
          options={SORTS.map(s => ({ value: s.value, label: t(s.key) }))}
        />
      </div>
      <Table
        caption={t('groups.list.caption', { count: formatNumber(rows.length) })}
        columns={columns}
        rows={shown}
        rowKey={g => g.groupId}
        state={state}
        emptyMessage={t('groups.list.empty')}
        emptyAction={
          <ButtonLink
            to={NEW_GROUP_ROUTE}
            icon="add"
            label={t('groups.list.new')}
          />
        }
        onRetry={reload}
      />
      {pages > 1 && (
        <nav className="pw-groups__pager" aria-label={t('groups.list.pager')}>
          <Button
            icon="back"
            label={t('groups.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(p => p - 1)}
          />
          <span>{t('groups.list.page', { page: page + 1, pages })}</span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('groups.list.next')}
            disabled={page + 1 >= pages}
            onClick={() => setPage(p => p + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
