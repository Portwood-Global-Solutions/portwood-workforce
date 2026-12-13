import { useEffect, useState } from 'react';
import type {
  AssignmentView,
  CloseOutResult,
  PortalClient,
  RosterActionType,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Heading,
  Notice,
  StatusBadge,
  Table,
  type TableColumn,
} from '@/ui';
import {
  ACTION_WORDS,
  PAGE_SIZE,
  STATUS_WORDS,
  actionsFor,
  byName,
  closeOutSplit,
  labelOf,
  messageFor,
  onShift,
} from './leadDayOf';
import { ImpactPanel, IncidentPanel, WalkInPanel } from './LeadPanels';

type Tool = 'walkIn' | 'impact' | 'incident' | 'closeOut' | null;
type Say = { tone: 'success' | 'danger' | 'info'; text: string } | null;

export interface ShiftDayProps {
  client: PortalClient;
  shiftId: string;
  today: Date;
}

/** One shift the lead leads: the roster, check-in taps, and the day's tools. */
export function ShiftDay({ client, shiftId, today }: ShiftDayProps) {
  const { t } = useI18n();
  const [rows, setRows] = useState<AssignmentView[] | null>(null);
  const [loadFailed, setLoadFailed] = useState<string | null>(null);
  const [reload, setReload] = useState(0);
  const [page, setPage] = useState(1);
  const [busy, setBusy] = useState<string | null>(null);
  const [tool, setTool] = useState<Tool>(null);
  const [say, setSay] = useState<Say>(null);
  const [closed, setClosed] = useState<CloseOutResult | null>(null);

  useEffect(() => {
    let live = true;
    client.assignment.listLedRoster({ shiftId }).then(
      answer => {
        if (live) setRows(byName(onShift(answer)));
      },
      (error: unknown) => {
        if (live) setLoadFailed(labelOf(error));
      }
    );
    return () => {
      live = false;
    };
  }, [client, shiftId, reload]);

  const failed = (error: unknown) =>
    setSay({ tone: 'danger', text: t(messageFor(labelOf(error))) });
  const done = (text: string) => {
    setSay({ tone: 'success', text });
    setTool(null);
    setReload(n => n + 1);
  };

  // A shift with another lead, or no session, shows its message and no roster.
  if (loadFailed) {
    return (
      <Notice tone="danger" role="alert">
        {t(messageFor(loadFailed))}
      </Notice>
    );
  }
  if (!rows) {
    return (
      <Notice tone="info" role="status">
        {t('leadDayOf.loading')}
      </Notice>
    );
  }

  const tap = async (row: AssignmentView, action: RosterActionType) => {
    setBusy(row.assignmentId);
    try {
      const [result] = await client.hours.applyLedRosterActions({
        actions: [
          {
            assignmentId: row.assignmentId,
            action,
            at: new Date().toISOString(),
          },
        ],
      });
      if (result?.errorKey)
        setSay({ tone: 'danger', text: t(messageFor(result.errorKey)) });
      else done(t('leadDayOf.action.saved'));
    } catch (error) {
      failed(error);
    } finally {
      setBusy(null);
    }
  };

  const split = closeOutSplit(rows);
  const closeOut = async () => {
    setBusy('closeOut');
    try {
      const result = await client.hours.closeOutLedShift({
        request: {
          shiftId,
          attendedAssignmentIds: split.came,
          noShowAssignmentIds: split.missed,
          leftEarly: [],
        },
      });
      setClosed(result);
      done(
        t('leadDayOf.closeOut.done', {
          completed: result.completed,
          noShows: result.noShows,
        })
      );
    } catch (error) {
      failed(error);
    } finally {
      setBusy(null);
    }
  };

  const pages = Math.max(1, Math.ceil(rows.length / PAGE_SIZE));
  const shown = rows.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
  const columns: TableColumn<AssignmentView>[] = [
    {
      id: 'name',
      header: t('leadDayOf.roster.name'),
      rowHeader: true,
      cell: row => (
        <>
          {row.contactName}
          {row.firstShift && (
            <StatusBadge tone="info" label={t('leadDayOf.roster.firstShift')} />
          )}
        </>
      ),
    },
    {
      id: 'status',
      header: t('leadDayOf.roster.status'),
      cell: row => t(STATUS_WORDS[row.status]),
    },
    {
      id: 'actions',
      header: t('leadDayOf.roster.actions'),
      cell: row => (
        <span className="pw-lead-day__taps">
          {actionsFor(row.status).map(action => (
            <Button
              key={action}
              label={t(ACTION_WORDS[action], { name: row.contactName })}
              icon={
                action === 'Undo'
                  ? 'back'
                  : action === 'NoShow'
                    ? 'close'
                    : 'check'
              }
              disabled={busy !== null || closed !== null}
              busy={busy === row.assignmentId}
              onClick={() => void tap(row, action)}
            />
          ))}
        </span>
      ),
    },
  ];

  const tools: [Exclude<Tool, null>, 'add' | 'list' | 'warning' | 'success'][] =
    [
      ['walkIn', 'add'],
      ['impact', 'list'],
      ['incident', 'warning'],
      ['closeOut', 'success'],
    ];

  return (
    <>
      {say && (
        <Notice
          tone={say.tone}
          role={say.tone === 'danger' ? 'alert' : 'status'}
        >
          {say.text}
        </Notice>
      )}
      <Table
        caption={t('leadDayOf.roster.caption')}
        columns={columns}
        rows={shown}
        rowKey={row => row.assignmentId}
        emptyMessage={t('leadDayOf.roster.none')}
      />
      {pages > 1 && (
        <nav
          className="pw-lead-day__pager"
          aria-label={t('leadDayOf.roster.caption')}
        >
          <Button
            label={t('leadDayOf.roster.prev')}
            icon="back"
            disabled={page === 1}
            onClick={() => setPage(page - 1)}
          />
          <span>{t('leadDayOf.roster.page', { page, pages })}</span>
          <Button
            label={t('leadDayOf.roster.next')}
            icon="next"
            iconPosition="end"
            disabled={page === pages}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      {!closed && (
        <div className="pw-lead-day__tools">
          {tools.map(([key, icon]) => (
            <Button
              key={key}
              label={t(`leadDayOf.${key}.open`)}
              icon={icon}
              aria-expanded={tool === key}
              onClick={() => setTool(tool === key ? null : key)}
            />
          ))}
        </div>
      )}
      {tool === 'walkIn' && (
        <WalkInPanel
          client={client}
          shiftId={shiftId}
          onDone={done}
          onFail={failed}
          onCancel={() => setTool(null)}
        />
      )}
      {tool === 'impact' && (
        <ImpactPanel
          client={client}
          shiftId={shiftId}
          today={today}
          onDone={done}
          onFail={failed}
          onCancel={() => setTool(null)}
        />
      )}
      {tool === 'incident' && (
        <IncidentPanel
          client={client}
          shiftId={shiftId}
          onDone={done}
          onFail={failed}
          onCancel={() => setTool(null)}
        />
      )}
      {tool === 'closeOut' && (
        <section className="pw-lead-day__panel" aria-labelledby="pw-lead-close">
          <Heading level={2} id="pw-lead-close">
            {t('leadDayOf.closeOut.heading')}
          </Heading>
          <p>{t('leadDayOf.closeOut.hint')}</p>
          <ul>
            <li>
              {t('leadDayOf.closeOut.came', { count: split.came.length })}
            </li>
            <li>
              {t('leadDayOf.closeOut.missed', { count: split.missed.length })}
            </li>
          </ul>
          <Button
            label={t('leadDayOf.closeOut.confirm')}
            icon="publish"
            variant="go"
            busy={busy === 'closeOut'}
            onClick={() => void closeOut()}
          />
          <Button
            label={t('leadDayOf.cancel')}
            icon="close"
            onClick={() => setTool(null)}
          />
        </section>
      )}
    </>
  );
}
