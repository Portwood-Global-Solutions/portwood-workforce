import { useEffect, useMemo, useState } from 'react';
import type {
  ConsoleClient,
  WaiverRosterRow,
  WaiverTemplateView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  Card,
  CheckboxField,
  DateField,
  Notice,
  Page,
  SelectField,
  StatusBadge,
  Table,
  usePageHelp,
  useToast,
  type TableColumn,
  type TableState,
} from '@/ui';
import { labeledErrorKey } from '@/wizard';
import { SignedCopiesDialog } from './SignedCopiesDialog';
import {
  needsRequest,
  ROW_STATE,
  rowKey,
  rowState,
  sendRequests,
  SIGNED_HELP,
  SIGNED_PAGE_SIZE,
  toQuery,
  type Filters,
} from './signedWaivers';
import './signedWaivers.css';

/**
 * Signed waivers (#/waivers/signed): who must sign which waiver and whether
 * they have, each person's signed copies, and Send request for the rest.
 */
export function SignedWaiversScreen({ client }: { client: ConsoleClient }) {
  const { t, plural, formatDate, formatDateTime } = useI18n();
  const toast = useToast();
  usePageHelp(SIGNED_HELP);
  const [waivers, setWaivers] = useState<WaiverTemplateView[]>([]);
  const [filters, setFilters] = useState<Filters>({
    templateId: 'all',
    show: 'all',
    day: '',
  });
  const [rows, setRows] = useState<WaiverRosterRow[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [sending, setSending] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const [person, setPerson] = useState<WaiverRosterRow | null>(null);

  useEffect(() => {
    client.waiver.listTemplates().then(
      found => setWaivers(found.filter(w => w.status === 'Active')),
      () => setWaivers([])
    );
  }, [client]);

  useEffect(() => {
    let active = true;
    client.waiver.listWaiverRoster({ query: toQuery(filters) }).then(
      found => {
        if (!active) return;
        setRows(found);
        setPage(0);
        setPicked(new Set());
        setState('ready');
      },
      () => active && setState('error')
    );
    return () => {
      active = false;
    };
  }, [client, filters, attempt]);

  const pages = Math.max(1, Math.ceil(rows.length / SIGNED_PAGE_SIZE));
  const shown = rows.slice(
    page * SIGNED_PAGE_SIZE,
    (page + 1) * SIGNED_PAGE_SIZE
  );
  const pickable = shown.filter(needsRequest);
  const allPicked =
    pickable.length > 0 && pickable.every(r => picked.has(rowKey(r)));
  const pickedRows = useMemo(
    () => rows.filter(r => picked.has(rowKey(r))),
    [rows, picked]
  );

  const toggle = (keys: string[], on: boolean) => {
    const next = new Set(picked);
    for (const key of keys) {
      if (on) next.add(key);
      else next.delete(key);
    }
    setPicked(next);
  };
  const setFilter = (name: keyof Filters, value: string) => {
    setState('loading');
    setFilters(current => ({ ...current, [name]: value }));
  };

  const send = async () => {
    setProblem(null);
    if (pickedRows.length === 0) {
      setProblem(t('signedWaivers.send.none'));
      return;
    }
    setSending(true);
    try {
      const { sent, failed } = await sendRequests(client, pickedRows);
      setPicked(new Set());
      toast.show({
        tone: 'success',
        message: plural('signedWaivers.send.done', sent),
      });
      if (failed > 0) setProblem(plural('signedWaivers.send.failed', failed));
    } catch (error) {
      setProblem(t(labeledErrorKey(error) ?? 'common.error.generic'));
    } finally {
      setSending(false);
    }
  };

  const columns: TableColumn<WaiverRosterRow>[] = [
    {
      id: 'name',
      header: t('signedWaivers.list.name'),
      cell: r =>
        needsRequest(r) ? (
          <CheckboxField
            name={`pick-${rowKey(r)}`}
            label={r.contactName}
            checked={picked.has(rowKey(r))}
            onChange={on => toggle([rowKey(r)], on)}
          />
        ) : (
          r.contactName
        ),
      rowHeader: true,
    },
    {
      id: 'waiver',
      header: t('signedWaivers.list.waiver'),
      cell: r => r.templateName,
    },
    {
      id: 'status',
      header: t('signedWaivers.list.status'),
      cell: r => {
        const s = ROW_STATE[rowState(r)];
        return <StatusBadge tone={s.tone} label={t(s.key)} />;
      },
    },
    {
      id: 'expires',
      header: t('signedWaivers.list.expires'),
      cell: r => (r.expiresOn ? formatDate(r.expiresOn) : ''),
    },
    {
      id: 'shift',
      header: t('signedWaivers.list.nextShift'),
      cell: r => (r.nextShiftStart ? formatDateTime(r.nextShiftStart) : ''),
    },
    {
      id: 'copies',
      header: t('signedWaivers.list.copies'),
      cell: r => (
        <Button
          icon="waiver"
          label={t('signedWaivers.list.see')}
          aria-label={t('signedWaivers.list.seeFor', { name: r.contactName })}
          onClick={() => setPerson(r)}
        />
      ),
      align: 'end',
    },
  ];

  return (
    <Page
      title={t('signedWaivers.title')}
      eyebrow={t('console.menu.section.people')}
      icon="waiver"
      intro={t('signedWaivers.intro')}
      actions={
        <Button
          variant="go"
          icon="message"
          label={t('signedWaivers.send.button')}
          busy={sending}
          busyLabel={t('signedWaivers.send.busy')}
          onClick={() => void send()}
        />
      }
    >
      <Card className="pw-signed-filters">
        <SelectField
          name="templateId"
          label={t('signedWaivers.filter.waiver')}
          value={filters.templateId}
          onChange={v => setFilter('templateId', v)}
          options={[
            { value: 'all', label: t('signedWaivers.filter.allWaivers') },
            ...waivers.map(w => ({ value: w.templateId, label: w.name })),
          ]}
        />
        <SelectField
          name="show"
          label={t('signedWaivers.filter.show')}
          value={filters.show}
          onChange={v => setFilter('show', v)}
          options={[
            { value: 'all', label: t('signedWaivers.filter.everyone') },
            { value: 'notSigned', label: t('signedWaivers.filter.notSigned') },
          ]}
        />
        <DateField
          name="day"
          label={t('signedWaivers.filter.day')}
          hint={t('signedWaivers.filter.dayHint')}
          value={filters.day}
          onChange={v => setFilter('day', v)}
        />
      </Card>
      {problem && (
        <Notice tone="danger" role="alert">
          {problem}
        </Notice>
      )}
      {pickable.length > 0 && (
        <CheckboxField
          name="pick-page"
          label={t('signedWaivers.list.pickPage')}
          checked={allPicked}
          onChange={on => toggle(pickable.map(rowKey), on)}
        />
      )}
      <Table
        caption={t('signedWaivers.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={rowKey}
        state={state}
        emptyMessage={t('signedWaivers.list.empty')}
        errorMessage={t('signedWaivers.list.error')}
        onRetry={() => {
          setState('loading');
          setAttempt(n => n + 1);
        }}
      />
      {pages > 1 && (
        <nav
          className="pw-signed-pager"
          aria-label={t('signedWaivers.list.pager')}
        >
          <Button
            icon="back"
            label={t('signedWaivers.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('signedWaivers.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('signedWaivers.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      <SignedCopiesDialog
        client={client}
        person={person}
        onClose={() => setPerson(null)}
      />
    </Page>
  );
}
