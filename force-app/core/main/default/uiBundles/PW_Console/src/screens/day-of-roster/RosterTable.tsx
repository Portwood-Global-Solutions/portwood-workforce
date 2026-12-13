import { useState } from 'react';
import type { AssignmentView, RosterActionType } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  StatusBadge,
  Table,
  type ButtonVariant,
  type IconName,
  type TableColumn,
  type TableState,
} from '@/ui';
import { actionKey, actionsFor, ROSTER_PAGE_SIZE, STATUS } from './dayOfRoster';

const LOOK: Record<
  RosterActionType,
  { variant: ButtonVariant; icon: IconName }
> = {
  CheckIn: { variant: 'go', icon: 'check' },
  CheckOut: { variant: 'go', icon: 'clock' },
  NoShow: { variant: 'plain', icon: 'close' },
  Undo: { variant: 'plain', icon: 'back' },
};

export interface RosterTableProps {
  rows: AssignmentView[];
  state: TableState;
  /** The row whose button is working, if any. */
  busyId: string | null;
  onAction: (row: AssignmentView, action: RosterActionType) => void;
  onRetry: () => void;
}

/** The people on a shift, a page at a time, with a button for each next step. */
export function RosterTable({
  rows,
  state,
  busyId,
  onAction,
  onRetry,
}: RosterTableProps) {
  const { t, formatNumber } = useI18n();
  const [page, setPage] = useState(0);
  const pages = Math.max(1, Math.ceil(rows.length / ROSTER_PAGE_SIZE));
  const current = Math.min(page, pages - 1);
  const shown = rows.slice(
    current * ROSTER_PAGE_SIZE,
    (current + 1) * ROSTER_PAGE_SIZE
  );

  const columns: TableColumn<AssignmentView>[] = [
    {
      id: 'name',
      header: t('dayOfRoster.roster.name'),
      cell: row => row.contactName,
      rowHeader: true,
    },
    {
      id: 'status',
      header: t('dayOfRoster.roster.status'),
      cell: row => (
        <StatusBadge
          tone={STATUS[row.status].tone}
          label={t(STATUS[row.status].key)}
        />
      ),
    },
    {
      id: 'hours',
      header: t('dayOfRoster.roster.hours'),
      cell: row => (row.hours == null ? '' : formatNumber(row.hours)),
      align: 'end',
    },
    {
      id: 'actions',
      header: t('dayOfRoster.roster.actions'),
      cell: row => (
        <div className="pw-roster__actions">
          {actionsFor(row.status).map(action => (
            <Button
              key={action}
              variant={LOOK[action].variant}
              icon={LOOK[action].icon}
              label={t(actionKey(action), { name: row.contactName })}
              busy={busyId === row.assignmentId}
              disabled={busyId !== null && busyId !== row.assignmentId}
              onClick={() => onAction(row, action)}
            />
          ))}
        </div>
      ),
    },
  ];

  return (
    <>
      <Table
        caption={t('dayOfRoster.roster.caption')}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        state={state}
        emptyMessage={t('dayOfRoster.roster.empty')}
        errorMessage={t('dayOfRoster.roster.loadFailed')}
        onRetry={onRetry}
      />
      {pages > 1 && (
        <nav
          className="pw-roster__pager"
          aria-label={t('dayOfRoster.roster.pager')}
        >
          <Button
            icon="back"
            label={t('dayOfRoster.roster.previous')}
            disabled={current === 0}
            onClick={() => setPage(current - 1)}
          />
          <span role="status">
            {t('dayOfRoster.roster.page', { page: current + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('dayOfRoster.roster.next')}
            disabled={current >= pages - 1}
            onClick={() => setPage(current + 1)}
          />
        </nav>
      )}
    </>
  );
}
