import { useEffect, useState } from 'react';
import {
  PwApiError,
  type ChapterView,
  type ConsoleClient,
} from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  SelectField,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import {
  CHAPTERS_HELP,
  chaptersErrorKey,
  NEW_CHAPTER_ROUTE,
} from './chapterWizard';
import { MoveDialog } from './MoveDialog';
import './chapters.css';

export const CHAPTERS_PAGE_SIZE = 25;
/** Settings, where an admin turns chapters on. */
export const SETTINGS_ROUTE = '/settings';
/** What listChapters answers while the chapters feature is off. */
export const FEATURE_OFF = 'PW_Error_Feature_Off';

type SortKey = 'name' | 'volunteers' | 'hours';

const SORTS: Record<SortKey, (a: ChapterView, b: ChapterView) => number> = {
  name: (a, b) =>
    a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }),
  volunteers: (a, b) => b.volunteers - a.volunteers,
  hours: (a, b) => b.hoursThisYear - a.hoursThisYear,
};

/** This calendar year, for the scorecards. */
export function thisYear(today: Date) {
  const year = String(today.getFullYear());
  return { startDate: `${year}-01-01`, endDate: `${year}-12-31` };
}

/**
 * Chapters (#/chapters): each chapter's scorecard for this year, 25 a page,
 * with a button to move programs or people into it. A chapter lead sees only
 * the chapters shared with them.
 */
export function ChaptersScreen({
  client,
  today = () => new Date(),
}: {
  client: ConsoleClient;
  today?: () => Date;
}) {
  const { t, formatNumber } = useI18n();
  const [range] = useState(() => thisYear(today()));
  const [rows, setRows] = useState<ChapterView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [error, setError] = useState('');
  const [off, setOff] = useState(false);
  const [sort, setSort] = useState<SortKey>('name');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  const [moving, setMoving] = useState<ChapterView | null>(null);
  usePageHelp(CHAPTERS_HELP);

  useEffect(() => {
    let active = true;
    client.chapters.listChapters({ range }).then(
      found => {
        if (!active) return;
        setRows(found);
        setState('ready');
      },
      failure => {
        if (!active) return;
        if (failure instanceof PwApiError && failure.labelKey === FEATURE_OFF) {
          setOff(true);
          return;
        }
        setError(t(chaptersErrorKey(failure)));
        setState('error');
      }
    );
    return () => {
      active = false;
    };
  }, [client, range, attempt, t]);

  const reload = () => {
    setState('loading');
    setAttempt(n => n + 1);
  };

  const sorted = [...rows].sort(
    (a, b) => SORTS[sort](a, b) || SORTS.name(a, b)
  );
  const pages = Math.max(1, Math.ceil(sorted.length / CHAPTERS_PAGE_SIZE));
  const shown = sorted.slice(
    page * CHAPTERS_PAGE_SIZE,
    (page + 1) * CHAPTERS_PAGE_SIZE
  );
  const counts = [
    [
      'volunteers',
      'chapters.list.volunteers',
      (c: ChapterView) => c.volunteers,
    ],
    ['programs', 'chapters.list.programs', (c: ChapterView) => c.programs],
    ['hours', 'chapters.list.hours', (c: ChapterView) => c.hoursThisYear],
  ] as const;
  const columns: TableColumn<ChapterView>[] = [
    {
      id: 'name',
      header: t('chapters.list.name'),
      cell: c => c.name,
      rowHeader: true,
    },
    { id: 'region', header: t('chapters.list.region'), cell: c => c.region },
    {
      id: 'lead',
      header: t('chapters.list.lead'),
      cell: c => c.coordinatorName ?? t('chapters.list.noLead'),
    },
    ...counts.map(([id, key, value]) => ({
      id,
      header: t(key),
      cell: (c: ChapterView) => formatNumber(value(c)),
      align: 'end' as const,
    })),
    {
      id: 'fillRate',
      header: t('chapters.list.fillRate'),
      cell: c =>
        t('chapters.list.percent', { value: Math.round(c.fillRate * 100) }),
      align: 'end',
    },
    {
      id: 'move',
      header: t('chapters.list.move'),
      cell: c => (
        <Button
          icon="share"
          label={t('chapters.list.moveButton')}
          aria-label={t('chapters.list.moveInto', { name: c.name })}
          onClick={() => setMoving(c)}
        />
      ),
    },
  ];

  return (
    <Page
      title={t('chapters.menu')}
      eyebrow={t('console.menu.section.people')}
      icon="place"
      intro={t('chapters.list.intro')}
      actions={
        !off && (
          <ButtonLink
            variant="go"
            to={NEW_CHAPTER_ROUTE}
            icon="add"
            label={t('chapters.list.new')}
          />
        )
      }
    >
      {off ? (
        <Notice tone="info" role="status" title={t('chapters.off.title')}>
          <p>{t('shared.error.featureOff')}</p>
          <ButtonLink
            to={SETTINGS_ROUTE}
            icon="settings"
            label={t('chapters.off.link')}
          />
        </Notice>
      ) : (
        <>
          <div className="pw-chapters-toolbar">
            <SelectField
              name="sort"
              label={t('chapters.list.sort')}
              value={sort}
              options={[
                { value: 'name', label: t('chapters.list.sortName') },
                {
                  value: 'volunteers',
                  label: t('chapters.list.sortVolunteers'),
                },
                { value: 'hours', label: t('chapters.list.sortHours') },
              ]}
              onChange={value => {
                setSort(value as SortKey);
                setPage(0);
              }}
            />
          </div>
          <Table
            caption={t('chapters.list.caption', { count: rows.length })}
            columns={columns}
            rows={shown}
            rowKey={c => c.chapterId}
            state={state}
            emptyMessage={t('chapters.list.empty')}
            emptyAction={
              <ButtonLink
                to={NEW_CHAPTER_ROUTE}
                icon="add"
                label={t('chapters.list.emptyAction')}
              />
            }
            errorMessage={error}
            onRetry={reload}
          />
          {pages > 1 && (
            <nav
              className="pw-chapters-pager"
              aria-label={t('chapters.list.pager')}
            >
              <Button
                icon="back"
                label={t('chapters.list.previous')}
                disabled={page === 0}
                onClick={() => setPage(page - 1)}
              />
              <span>{t('chapters.list.page', { page: page + 1, pages })}</span>
              <Button
                icon="next"
                iconPosition="end"
                label={t('chapters.list.next')}
                disabled={page >= pages - 1}
                onClick={() => setPage(page + 1)}
              />
            </nav>
          )}
        </>
      )}
      {moving && (
        <MoveDialog
          client={client}
          chapter={moving}
          onClose={() => setMoving(null)}
          onMoved={() => setAttempt(n => n + 1)}
        />
      )}
    </Page>
  );
}
