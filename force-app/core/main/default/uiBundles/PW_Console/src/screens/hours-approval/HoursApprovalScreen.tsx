import { useEffect, useMemo, useState } from 'react';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { HoursApprovalItem, HoursStatus } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  CheckboxField,
  DateField,
  Notice,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  type SelectOption,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  EMPTY_FILTER,
  SORT_KEYS,
  datesOutOfOrder,
  pageCount,
  pageOf,
  sortItems,
  summarize,
  toQueueFilter,
  type FilterAnswers,
  type SortKey,
} from './queue';
import { RejectDialog } from './RejectDialog';
import './hoursApproval.css';

export const HOURS_APPROVAL_HELP = 'approve-hours';

const SOURCE_KEYS: Record<HoursApprovalItem['source'], MessageKey> = {
  Shift: 'hours.approval.source.shift',
  TimeEntry: 'hours.approval.source.timeEntry',
  Placement: 'hours.approval.source.placement',
};

interface Outcome {
  tone: StatusTone;
  lines: string[];
}

/** The hours approval queue: filter, pick lines, then approve or reject them together. */
export function HoursApprovalScreen() {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  usePageHelp(HOURS_APPROVAL_HELP);

  const [filter, setFilter] = useState<FilterAnswers>(EMPTY_FILTER);
  const [sort, setSort] = useState<SortKey>('dateNewest');
  const [page, setPage] = useState(1);
  const [items, setItems] = useState<HoursApprovalItem[]>([]);
  const [reload, setReload] = useState(0);
  // The query the shown lines answer; while it differs from the current one, the list is loading.
  const [loaded, setLoaded] = useState<{ query: string; error?: string }>({
    query: '',
  });
  const [programs, setPrograms] = useState<SelectOption[]>([]);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [busy, setBusy] = useState<HoursStatus | null>(null);
  const [rejectOpen, setRejectOpen] = useState(false);
  const [pickError, setPickError] = useState(false);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const badDates = datesOutOfOrder(filter);
  const query = JSON.stringify({ filter, reload });
  let state: TableState = 'ready';
  if (!badDates && loaded.query !== query) state = 'loading';
  else if (loaded.error) state = 'error';

  useEffect(() => {
    let active = true;
    client.shiftGeneration
      .listPrograms({})
      .then(found => {
        if (active) {
          setPrograms(found.map(p => ({ value: p.programId, label: p.name })));
        }
      })
      // Without programs the list still works; the filter offers none.
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, [client]);

  useEffect(() => {
    if (badDates) return undefined;
    let active = true;
    client.hours
      .listHoursForApproval({ filter: toQueueFilter(filter) })
      .then(found => {
        if (!active) return;
        setItems(found);
        setPicked(new Set());
        setPage(1);
        setLoaded({ query });
      })
      .catch((error: unknown) => {
        if (!active) return;
        setLoaded({ query, error: apiErrorMessage(error, t) });
      });
    return () => {
      active = false;
    };
  }, [client, filter, badDates, query, t]);

  const sorted = useMemo(() => sortItems(items, sort), [items, sort]);
  const pages = pageCount(sorted.length);
  const current = Math.min(page, pages);
  const shown = pageOf(sorted, current);
  const pageAllPicked =
    shown.length > 0 && shown.every(item => picked.has(item.recordId));

  const change = (next: Partial<FilterAnswers>) =>
    setFilter(prev => ({ ...prev, ...next }));

  const togglePick = (ids: string[], on: boolean) => {
    setPickError(false);
    setPicked(prev => {
      const next = new Set(prev);
      ids.forEach(id => (on ? next.add(id) : next.delete(id)));
      return next;
    });
  };

  const decide = async (outcomeStatus: HoursStatus, note?: string) => {
    const recordIds = [...picked];
    setBusy(outcomeStatus);
    setOutcome(null);
    try {
      const results = await client.hours.decideHours({
        decision: { recordIds, outcome: outcomeStatus, note: note ?? null },
      });
      const summary = summarize(results);
      const done = new Set(summary.succeeded);
      setItems(prev => prev.filter(item => !done.has(item.recordId)));
      setPicked(prev => new Set([...prev].filter(id => !done.has(id))));
      setRejectOpen(false);
      const lines = [
        i18n.plural(
          outcomeStatus === 'Approved'
            ? 'hours.approval.approved'
            : 'hours.approval.rejected',
          summary.succeeded.length
        ),
      ];
      if (summary.failed > 0) {
        const reasonKey = summary.errorKey
          ? keyByCustomLabel[summary.errorKey]
          : undefined;
        lines.push(
          i18n.plural('hours.approval.notChanged', summary.failed, {
            reason: t(reasonKey ?? 'shared.error.unexpected'),
          })
        );
      }
      setOutcome({ tone: summary.failed > 0 ? 'warning' : 'success', lines });
    } catch (error: unknown) {
      setRejectOpen(false);
      setOutcome({ tone: 'danger', lines: [apiErrorMessage(error, t)] });
    } finally {
      setBusy(null);
    }
  };

  const start = (outcomeStatus: HoursStatus) => {
    if (picked.size === 0) {
      setPickError(true);
      return;
    }
    if (outcomeStatus === 'Rejected') setRejectOpen(true);
    else void decide('Approved');
  };

  const columns: TableColumn<HoursApprovalItem>[] = [
    {
      id: 'pick',
      header: t('hours.approval.col.pick'),
      cell: item => (
        <input
          type="checkbox"
          className="pw-checkbox__input"
          checked={picked.has(item.recordId)}
          aria-label={t('hours.approval.pickRow', {
            name: item.contactName,
            date: i18n.formatDate(item.workDate),
          })}
          onChange={event => togglePick([item.recordId], event.target.checked)}
        />
      ),
    },
    {
      id: 'person',
      header: t('hours.approval.col.person'),
      rowHeader: true,
      cell: item => item.contactName,
    },
    {
      id: 'date',
      header: t('hours.approval.col.date'),
      cell: item => i18n.formatDate(item.workDate),
    },
    {
      id: 'work',
      header: t('hours.approval.col.work'),
      cell: item => item.shiftName ?? t(SOURCE_KEYS[item.source]),
    },
    {
      id: 'hours',
      header: t('hours.approval.col.hours'),
      align: 'end',
      cell: item => (
        <>
          {i18n.formatNumber(item.hours)}
          {item.expectedHours != null && item.expectedHours !== item.hours && (
            <span className="pw-muted pw-hours-approval__expected">
              {t('hours.approval.expected', {
                hours: i18n.formatNumber(item.expectedHours),
              })}
            </span>
          )}
        </>
      ),
    },
    {
      id: 'check',
      header: t('hours.approval.col.check'),
      cell: item =>
        item.flagged ? (
          <>
            <StatusBadge tone="warning" label={t('hours.approval.flagged')} />
            {item.flagReason && (
              <span className="pw-muted pw-hours-approval__reason">
                {item.flagReason}
              </span>
            )}
          </>
        ) : (
          <StatusBadge tone="success" label={t('hours.approval.fine')} />
        ),
    },
  ];

  return (
    <Page
      title={t('hours.approval.title')}
      intro={t('hours.approval.intro')}
      actions={
        <ButtonLink
          to="/hours/new"
          icon="add"
          label={t('hours.approval.logHours')}
        />
      }
    >
      <fieldset className="pw-hours-approval__filters">
        <legend>{t('hours.approval.filters')}</legend>
        <SelectField
          name="programId"
          label={t('hours.approval.filter.program')}
          hint={t('hours.approval.filter.programHint')}
          value={filter.programId}
          options={programs}
          onChange={programId => change({ programId })}
        />
        <DateField
          name="from"
          label={t('hours.approval.filter.from')}
          value={filter.from}
          onChange={from => change({ from })}
        />
        <DateField
          name="to"
          label={t('hours.approval.filter.to')}
          value={filter.to}
          onChange={to => change({ to })}
          error={
            badDates ? t('hours.approval.filter.datesOutOfOrder') : undefined
          }
        />
        <CheckboxField
          name="flaggedOnly"
          label={t('hours.approval.filter.flagged')}
          checked={filter.flaggedOnly}
          onChange={flaggedOnly => change({ flaggedOnly })}
        />
        <SelectField
          name="sort"
          label={t('hours.approval.sort')}
          value={sort}
          options={SORT_KEYS.map(key => ({
            value: key,
            label: t(`hours.approval.sort.${key}`),
          }))}
          onChange={value => {
            if (value) setSort(value as SortKey);
            setPage(1);
          }}
        />
      </fieldset>

      {outcome && (
        <Notice tone={outcome.tone} role="status">
          {outcome.lines.map(line => (
            <p key={line}>{line}</p>
          ))}
        </Notice>
      )}

      <div className="pw-hours-approval__bar">
        <p role="status" className="pw-muted">
          {state === 'ready' &&
            `${i18n.plural('hours.approval.waiting', items.length)} ${i18n.plural('hours.approval.picked', picked.size)}`}
        </p>
        <CheckboxField
          name="pickPage"
          label={t('hours.approval.pickPage')}
          checked={pageAllPicked}
          onChange={on =>
            togglePick(
              shown.map(item => item.recordId),
              on
            )
          }
        />
        <Button
          variant="go"
          icon="check"
          label={t('hours.approval.approve')}
          busy={busy === 'Approved'}
          busyLabel={t('hours.approval.saving')}
          onClick={() => start('Approved')}
        />
        <Button
          icon="close"
          label={t('hours.approval.reject')}
          onClick={() => start('Rejected')}
        />
      </div>
      {pickError && (
        <Notice tone="warning" role="alert">
          {t('hours.approval.pickFirst')}
        </Notice>
      )}

      <Table
        caption={t('hours.approval.table.caption')}
        columns={columns}
        rows={shown}
        rowKey={item => item.recordId}
        state={state}
        emptyMessage={t('hours.approval.empty')}
        errorMessage={loaded.error}
        onRetry={() => setReload(n => n + 1)}
      />

      {pages > 1 && (
        <nav
          className="pw-hours-approval__pages"
          aria-label={t('hours.approval.pages')}
        >
          <Button
            icon="back"
            label={t('hours.approval.pagePrevious')}
            disabled={current <= 1}
            onClick={() => setPage(current - 1)}
          />
          <span>
            {t('hours.approval.pageStatus', { page: current, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('hours.approval.pageNext')}
            disabled={current >= pages}
            onClick={() => setPage(current + 1)}
          />
        </nav>
      )}

      <RejectDialog
        open={rejectOpen}
        busy={busy === 'Rejected'}
        onOpenChange={setRejectOpen}
        onReject={note => void decide('Rejected', note)}
      />
    </Page>
  );
}
