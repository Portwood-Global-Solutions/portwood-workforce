import { useEffect, useState } from 'react';
import type {
  ConsoleClient,
  Decision,
  ExpenseClaimView,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  CheckboxField,
  HowItWorks,
  LinkButton,
  Notice,
  Page,
  SelectField,
  Table,
  TextField,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  errorMessageKey,
  isSortChoice,
  kindKey,
  MAX_PICKED,
  money,
  NOTE_MAX,
  pageCount,
  pageOf,
  BATCHES_ROUTE,
  PAYOUT_ROUTE,
  SORT_KEYS,
  sortClaims,
  STIPENDS_HELP,
  summarize,
  TOO_MANY_KEY,
  type SortChoice,
} from './stipends';
import './stipends.css';

interface Message {
  tone: StatusTone;
  text: string;
}

/**
 * Stipends and expenses (#/stipends): Submitted claims, a page at a time,
 * with Approve and Reject for the picked ones and a way to build a payout.
 */
export function StipendsScreen({ client }: { client: ConsoleClient }) {
  const i18n = useI18n();
  const { t, formatDate } = i18n;
  const [rows, setRows] = useState<ExpenseClaimView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [attempt, setAttempt] = useState(0);
  const [page, setPage] = useState(0);
  const [sortBy, setSortBy] = useState<SortChoice>('date');
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState<Decision | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
  usePageHelp(STIPENDS_HELP);

  useEffect(() => {
    let active = true;
    client.providerSlots.listExpenseClaims({ statuses: ['Submitted'] }).then(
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
  }, [client, attempt]);

  const retry = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const sorted = sortClaims(rows, sortBy);
  const pages = pageCount(sorted.length);

  const togglePick = (id: string, on: boolean) => {
    setPicked(now => {
      const next = new Set(now);
      if (on) next.add(id);
      else next.delete(id);
      return next;
    });
  };

  const decide = async (outcome: Decision) => {
    if (picked.size > MAX_PICKED) {
      setMessage({ tone: 'danger', text: t(TOO_MANY_KEY) });
      return;
    }
    setBusy(outcome);
    setMessage(null);
    try {
      const results = await client.providerSlots.decideExpenseClaims({
        claimIds: [...picked],
        outcome,
        note: note.trim() || null,
      });
      const summary = summarize(results);
      const left = rows.filter(row => !summary.saved.has(row.claimId));
      setRows(left);
      setPicked(now => new Set([...now].filter(id => !summary.saved.has(id))));
      setPage(now => Math.min(now, pageCount(left.length) - 1));
      if (summary.firstFailure) {
        setMessage({
          tone: 'warning',
          text: i18n.plural(
            'stipendsScreen.list.notChanged',
            summary.failedCount,
            {
              reason: t(summary.firstFailure),
            }
          ),
        });
      } else {
        setNote('');
        setMessage({
          tone: 'success',
          text: i18n.plural(
            outcome === 'Approved'
              ? 'stipendsScreen.list.approved'
              : 'stipendsScreen.list.rejected',
            summary.saved.size
          ),
        });
      }
    } catch (error: unknown) {
      setMessage({ tone: 'danger', text: t(errorMessageKey(error)) });
    } finally {
      setBusy(null);
    }
  };

  const person = (c: ExpenseClaimView) =>
    c.contactName || t('stipendsScreen.list.unknown');
  const columns: TableColumn<ExpenseClaimView>[] = [
    {
      id: 'pick',
      header: t('stipendsScreen.list.pick'),
      cell: c => (
        <input
          type="checkbox"
          className="pw-checkbox__input"
          aria-label={t('stipendsScreen.list.pickOne', {
            person: person(c),
            date: formatDate(c.claimDate),
          })}
          checked={picked.has(c.claimId)}
          onChange={event => togglePick(c.claimId, event.target.checked)}
        />
      ),
    },
    {
      id: 'person',
      header: t('stipendsScreen.list.person'),
      cell: person,
      rowHeader: true,
    },
    {
      id: 'kind',
      header: t('stipendsScreen.list.kind'),
      cell: c => t(kindKey(c.kind)),
    },
    {
      id: 'date',
      header: t('stipendsScreen.list.date'),
      cell: c => formatDate(c.claimDate),
    },
    {
      id: 'amount',
      header: t('stipendsScreen.list.amount'),
      cell: c => money(c.amount),
      align: 'end',
    },
  ];

  const shown = pageOf(sorted, page);
  const allPicked =
    shown.length > 0 && shown.every(row => picked.has(row.claimId));
  const pickPage = (on: boolean) =>
    setPicked(now => {
      const next = new Set(now);
      for (const row of shown) {
        if (on) next.add(row.claimId);
        else next.delete(row.claimId);
      }
      return next;
    });

  return (
    <Page
      title={t('stipendsScreen.list.title')}
      eyebrow={t('console.menu.section.setup')}
      icon="check"
      intro={t('stipendsScreen.list.intro')}
      actions={
        <>
          <ButtonLink
            to={BATCHES_ROUTE}
            variant="plain"
            icon="list"
            label={t('stipendsScreen.list.batches')}
          />
          <ButtonLink
            to={PAYOUT_ROUTE}
            icon="add"
            label={t('stipendsScreen.list.buildPayout')}
          />
        </>
      }
    >
      <HowItWorks
        title={t('stipendsScreen.how.title')}
        steps={[
          t('stipendsScreen.how.pick'),
          t('stipendsScreen.how.build'),
          t('stipendsScreen.how.download'),
        ]}
      />
      {message && (
        <Notice
          tone={message.tone}
          role={message.tone === 'danger' ? 'alert' : 'status'}
        >
          {message.text}
        </Notice>
      )}
      {rows.length > 0 && (
        <div className="pw-stipends__toolbar">
          <CheckboxField
            name="pickPage"
            label={t('stipendsScreen.list.pickPage')}
            checked={allPicked}
            onChange={pickPage}
          />
          <SelectField
            name="sortBy"
            required
            label={t('stipendsScreen.list.sort')}
            value={sortBy}
            options={Object.entries(SORT_KEYS).map(([value, key]) => ({
              value,
              label: t(key),
            }))}
            onChange={value => {
              if (isSortChoice(value)) {
                setSortBy(value);
                setPage(0);
              }
            }}
          />
        </div>
      )}
      {picked.size > 0 && (
        <div
          className="pw-stipends__picked"
          role="group"
          aria-label={i18n.plural('stipendsScreen.list.picked', picked.size)}
        >
          <span className="pw-stipends__count">
            {i18n.plural('stipendsScreen.list.picked', picked.size)}
          </span>
          {allPicked && picked.size < rows.length && (
            <LinkButton
              icon="check"
              label={i18n.plural('stipendsScreen.list.pickAll', rows.length)}
              onClick={() => setPicked(new Set(rows.map(row => row.claimId)))}
            />
          )}
          <TextField
            name="note"
            label={t('stipendsScreen.list.note')}
            hint={t('stipendsScreen.list.noteHint')}
            maxLength={NOTE_MAX}
            value={note}
            onChange={setNote}
          />
          <Button
            variant="go"
            icon="check"
            label={i18n.plural('stipendsScreen.list.approveCount', picked.size)}
            busy={busy === 'Approved'}
            busyLabel={t('stipendsScreen.list.approving')}
            disabled={busy !== null}
            onClick={() => void decide('Approved')}
          />
          <Button
            icon="close"
            label={i18n.plural('stipendsScreen.list.rejectCount', picked.size)}
            busy={busy === 'Declined'}
            busyLabel={t('stipendsScreen.list.rejecting')}
            disabled={busy !== null}
            onClick={() => void decide('Declined')}
          />
        </div>
      )}
      <Table
        caption={t('stipendsScreen.list.caption', { count: rows.length })}
        columns={columns}
        rows={shown}
        rowKey={c => c.claimId}
        state={state}
        emptyMessage={t('stipendsScreen.list.empty')}
        emptyAction={
          <ButtonLink
            to={PAYOUT_ROUTE}
            icon="add"
            label={t('stipendsScreen.list.emptyAction')}
          />
        }
        onRetry={retry}
      />
      {pages > 1 && (
        <nav
          className="pw-stipends__pager"
          aria-label={t('stipendsScreen.list.pager')}
        >
          <Button
            icon="back"
            label={t('stipendsScreen.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('stipendsScreen.list.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('stipendsScreen.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
    </Page>
  );
}
