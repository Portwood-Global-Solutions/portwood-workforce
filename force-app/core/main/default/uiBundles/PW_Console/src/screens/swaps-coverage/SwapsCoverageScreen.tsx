import {
  useEffect,
  useMemo,
  useRef,
  useState,
  type KeyboardEvent,
} from 'react';
import { useSearchParams } from 'react-router';
import { apiErrorMessage, useConsoleClient } from '@/api/ApiProvider';
import type { CoverageView, Decision, SwapOffer } from '@/api/generated';
import { keyByCustomLabel } from '@/i18n/generated/catalog';
import { useI18n } from '@/i18n';
import {
  Button,
  CheckboxField,
  Notice,
  Page,
  SelectField,
  Table,
  TextAreaField,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { CoverageList } from './CoverageList';
import { FindCoverDialog, type CoverTarget } from './FindCoverDialog';
import {
  SORT_KEYS,
  localTime,
  pageCount,
  pageOf,
  sortSwaps,
  summarize,
  type SortKey,
} from './swapsQueue';
import './swapsCoverage.css';

export const SWAPS_COVERAGE_HELP = 'approve-swaps-and-find-cover';

/** The note goes in the email to both people (SwapDecision.note). */
const NOTE_MAX = 1000;

const TABS = ['swaps', 'coverage'] as const;
type Tab = (typeof TABS)[number];

interface Outcome {
  tone: StatusTone;
  lines: string[];
}

/** Swaps waiting for approval, and cover requests: approve or decline swaps, and ask for cover on a shift. */
export function SwapsCoverageScreen() {
  const i18n = useI18n();
  const { t } = i18n;
  const client = useConsoleClient();
  usePageHelp(SWAPS_COVERAGE_HELP);
  const [params, setParams] = useSearchParams();
  const linkedShift = params.get('shift');

  const [tab, setTab] = useState<Tab>('swaps');
  const tabRefs = useRef<Record<Tab, HTMLButtonElement | null>>({
    swaps: null,
    coverage: null,
  });
  const [swaps, setSwaps] = useState<SwapOffer[]>([]);
  const [reload, setReload] = useState(0);
  const [loaded, setLoaded] = useState<{ reload: number; error?: string }>({
    reload: -1,
  });
  const [sort, setSort] = useState<SortKey>('soonest');
  const [page, setPage] = useState(1);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [rowErrors, setRowErrors] = useState<Map<string, string>>(new Map());
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState<Decision | null>(null);
  const [pickError, setPickError] = useState(false);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const [cover, setCover] = useState<CoverTarget | null>(
    linkedShift ? { shiftId: linkedShift } : null
  );
  const [coverageReload, setCoverageReload] = useState(0);

  let state: TableState = 'ready';
  if (loaded.reload !== reload) state = 'loading';
  else if (loaded.error) state = 'error';

  useEffect(() => {
    let active = true;
    client.swaps
      .listSwapsForApproval()
      .then(found => {
        if (!active) return;
        setSwaps(found);
        setPicked(new Set());
        setPage(1);
        setLoaded({ reload });
      })
      .catch((error: unknown) => {
        if (active) setLoaded({ reload, error: apiErrorMessage(error, t) });
      });
    return () => {
      active = false;
    };
  }, [client, reload, t]);

  const sorted = useMemo(() => sortSwaps(swaps, sort), [swaps, sort]);
  const pages = pageCount(sorted.length);
  const current = Math.min(page, pages);
  const shown = pageOf(sorted, current);
  const pageAllPicked =
    shown.length > 0 && shown.every(swap => picked.has(swap.swapId));

  const messageFor = (labelKey: string | null) =>
    t(
      (labelKey ? keyByCustomLabel[labelKey] : undefined) ??
        'shared.error.unexpected'
    );

  const togglePick = (ids: string[], on: boolean) => {
    setPickError(false);
    setPicked(prev => {
      const next = new Set(prev);
      ids.forEach(id => (on ? next.add(id) : next.delete(id)));
      return next;
    });
  };

  const decide = async (decision: Decision) => {
    if (picked.size === 0) {
      setPickError(true);
      return;
    }
    setBusy(decision);
    setOutcome(null);
    try {
      const results = await client.swaps.decideSwaps({
        decision: {
          swapIds: [...picked],
          outcome: decision,
          note: note.trim() || null,
        },
      });
      const summary = summarize(results);
      const done = new Set(summary.succeeded);
      setSwaps(prev => prev.filter(swap => !done.has(swap.swapId)));
      setPicked(prev => new Set([...prev].filter(id => !done.has(id))));
      setRowErrors(
        new Map(
          [...summary.failed].map(([id, key]) => [
            id,
            t('swaps.coverage.rowError', { reason: messageFor(key) }),
          ])
        )
      );
      if (summary.succeeded.length > 0) setNote('');
      const lines = [
        i18n.plural(
          decision === 'Approved'
            ? 'swaps.coverage.approved'
            : 'swaps.coverage.declined',
          summary.succeeded.length
        ),
      ];
      const firstFailure = [...summary.failed.values()][0];
      if (summary.failed.size > 0) {
        lines.push(
          i18n.plural('swaps.coverage.notChanged', summary.failed.size, {
            reason: messageFor(firstFailure ?? null),
          })
        );
      }
      setOutcome({
        tone: summary.failed.size > 0 ? 'warning' : 'success',
        lines,
      });
    } catch (error: unknown) {
      setOutcome({ tone: 'danger', lines: [apiErrorMessage(error, t)] });
    } finally {
      setBusy(null);
    }
  };

  const coverSent = (coverage: CoverageView) => {
    setCover(null);
    if (linkedShift) setParams({}, { replace: true });
    setOutcome({
      tone: 'success',
      lines: [t('swaps.coverage.coverSent', { shift: coverage.shiftName })],
    });
    setCoverageReload(n => n + 1);
    setTab('coverage');
  };

  const closeCover = () => {
    setCover(null);
    if (linkedShift) setParams({}, { replace: true });
  };

  const moveTab = (event: KeyboardEvent<HTMLButtonElement>) => {
    const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
    if (step === undefined) return;
    event.preventDefault();
    const next = TABS[(TABS.indexOf(tab) + step + TABS.length) % TABS.length]!;
    setTab(next);
    tabRefs.current[next]?.focus();
  };

  const columns: TableColumn<SwapOffer>[] = [
    {
      id: 'pick',
      header: t('swaps.coverage.col.pick'),
      cell: swap => (
        <input
          type="checkbox"
          className="pw-checkbox__input"
          checked={picked.has(swap.swapId)}
          aria-label={t('swaps.coverage.pickRow', {
            shift: swap.shiftName,
            name: swap.offeredByName,
          })}
          onChange={event => togglePick([swap.swapId], event.target.checked)}
        />
      ),
    },
    {
      id: 'shift',
      header: t('swaps.coverage.col.shift'),
      rowHeader: true,
      cell: swap => (
        <>
          {swap.shiftName}
          {rowErrors.has(swap.swapId) && (
            <span className="pw-swaps-coverage__row-error" role="alert">
              {rowErrors.get(swap.swapId)}
            </span>
          )}
        </>
      ),
    },
    {
      id: 'when',
      header: t('swaps.coverage.col.when'),
      cell: swap =>
        t('swaps.coverage.whenAt', {
          date: i18n.formatDate(new Date(swap.startsAt)),
          time: i18n.formatTime(localTime(swap.startsAt)),
        }),
    },
    {
      id: 'offeredBy',
      header: t('swaps.coverage.col.offeredBy'),
      cell: swap => swap.offeredByName,
    },
    {
      id: 'claimedBy',
      header: t('swaps.coverage.col.claimedBy'),
      cell: swap => swap.claimedByName ?? '',
    },
    {
      id: 'note',
      header: t('swaps.coverage.col.note'),
      cell: swap => swap.note ?? '',
    },
    {
      id: 'cover',
      header: t('swaps.coverage.col.cover'),
      cell: swap => (
        <Button
          icon="people"
          label={t('swaps.coverage.findCover')}
          aria-label={t('swaps.coverage.findCoverFor', {
            shift: swap.shiftName,
          })}
          onClick={() =>
            setCover({ shiftId: swap.shiftId, shiftName: swap.shiftName })
          }
        />
      ),
    },
  ];

  const tabLabel: Record<Tab, string> = {
    swaps: t('swaps.coverage.tab.swaps'),
    coverage: t('swaps.coverage.tab.coverage'),
  };

  return (
    <Page title={t('swaps.coverage.title')} intro={t('swaps.coverage.intro')}>
      {outcome && (
        <Notice tone={outcome.tone} role="status">
          {outcome.lines.map(line => (
            <p key={line}>{line}</p>
          ))}
        </Notice>
      )}

      <div
        role="tablist"
        aria-label={t('swaps.coverage.views')}
        className="pw-swaps-coverage__tabs"
      >
        {TABS.map(id => (
          <button
            key={id}
            ref={element => {
              tabRefs.current[id] = element;
            }}
            type="button"
            role="tab"
            id={`pw-swaps-tab-${id}`}
            aria-selected={tab === id}
            aria-controls={`pw-swaps-panel-${id}`}
            tabIndex={tab === id ? 0 : -1}
            className="pw-swaps-coverage__tab"
            onClick={() => setTab(id)}
            onKeyDown={moveTab}
          >
            {tabLabel[id]}
          </button>
        ))}
      </div>

      {tab === 'swaps' && (
        <div
          role="tabpanel"
          id="pw-swaps-panel-swaps"
          aria-labelledby="pw-swaps-tab-swaps"
        >
          <div className="pw-swaps-coverage__bar">
            <SelectField
              name="sort"
              label={t('swaps.coverage.sort')}
              value={sort}
              options={SORT_KEYS.map(key => ({
                value: key,
                label: t(`swaps.coverage.sort.${key}`),
              }))}
              onChange={value => {
                if (value) setSort(value as SortKey);
                setPage(1);
              }}
            />
            <p role="status" className="pw-muted">
              {state === 'ready' &&
                `${i18n.plural('swaps.coverage.waiting', swaps.length)} ${i18n.plural('swaps.coverage.picked', picked.size)}`}
            </p>
            <CheckboxField
              name="pickPage"
              label={t('swaps.coverage.pickPage')}
              checked={pageAllPicked}
              onChange={on =>
                togglePick(
                  shown.map(swap => swap.swapId),
                  on
                )
              }
            />
          </div>

          <Table
            caption={t('swaps.coverage.table.caption')}
            columns={columns}
            rows={shown}
            rowKey={swap => swap.swapId}
            state={state}
            emptyMessage={t('swaps.coverage.empty')}
            errorMessage={loaded.error}
            onRetry={() => setReload(n => n + 1)}
          />

          {pages > 1 && (
            <nav
              className="pw-swaps-coverage__bar"
              aria-label={t('swaps.coverage.pages')}
            >
              <Button
                icon="back"
                label={t('swaps.coverage.pagePrevious')}
                disabled={current <= 1}
                onClick={() => setPage(current - 1)}
              />
              <span>
                {t('swaps.coverage.pageStatus', { page: current, pages })}
              </span>
              <Button
                icon="next"
                iconPosition="end"
                label={t('swaps.coverage.pageNext')}
                disabled={current >= pages}
                onClick={() => setPage(current + 1)}
              />
            </nav>
          )}

          <TextAreaField
            name="note"
            label={t('swaps.coverage.note')}
            hint={t('swaps.coverage.noteHint')}
            value={note}
            onChange={setNote}
            maxLength={NOTE_MAX}
            rows={2}
          />
          {pickError && (
            <Notice tone="warning" role="alert">
              {t('swaps.coverage.pickFirst')}
            </Notice>
          )}
          <div className="pw-swaps-coverage__bar">
            <Button
              variant="go"
              icon="check"
              label={t('swaps.coverage.approve')}
              busy={busy === 'Approved'}
              busyLabel={t('swaps.coverage.saving')}
              onClick={() => void decide('Approved')}
            />
            <Button
              icon="close"
              label={t('swaps.coverage.decline')}
              busy={busy === 'Declined'}
              busyLabel={t('swaps.coverage.saving')}
              onClick={() => void decide('Declined')}
            />
          </div>
        </div>
      )}

      {tab === 'coverage' && (
        <div
          role="tabpanel"
          id="pw-swaps-panel-coverage"
          aria-labelledby="pw-swaps-tab-coverage"
        >
          <CoverageList reload={coverageReload} />
        </div>
      )}

      <FindCoverDialog target={cover} onClose={closeCover} onSent={coverSent} />
    </Page>
  );
}
