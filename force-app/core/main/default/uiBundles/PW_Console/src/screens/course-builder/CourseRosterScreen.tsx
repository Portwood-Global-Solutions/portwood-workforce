import { useEffect, useState } from 'react';
import type {
  ConsoleClient,
  CourseEnrollmentView,
  RecordResult,
} from '@/api/generated';
import { useI18n, type MessageKey } from '@/i18n';
import {
  Button,
  ButtonLink,
  Notice,
  Page,
  StatusBadge,
  Table,
  usePageHelp,
  type StatusTone,
  type TableColumn,
  type TableState,
} from '@/ui';
import { COURSES_ROUTE } from './courseWizard';
import {
  errorKey,
  MAX_PICKED,
  outcomeOf,
  ROSTER_PAGE_SIZE,
  statusOf,
  TOO_MANY_KEY,
} from './courseRoster';
import { EnrollDialog } from './EnrollDialog';
import { ResultsDialog } from './ResultsDialog';
import './courses.css';

export const ROSTER_HELP = 'manage-who-takes-a-course';

interface Message {
  tone: StatusTone;
  text: string;
}

/** A course page (#/training/courses/:courseId): who takes the course, and how they did. */
export function CourseRosterScreen({
  client,
  courseId,
}: {
  client: ConsoleClient;
  courseId: string;
}) {
  const { t, plural, formatDate, formatNumber } = useI18n();
  const [name, setName] = useState<string | null>(null);
  const [rows, setRows] = useState<CourseEnrollmentView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [failure, setFailure] = useState<MessageKey | null>(null);
  const [reload, setReload] = useState(0);
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [enrolling, setEnrolling] = useState(false);
  const [recording, setRecording] = useState<CourseEnrollmentView[]>([]);
  const [message, setMessage] = useState<Message | null>(null);
  const [busy, setBusy] = useState(false);
  usePageHelp(ROSTER_HELP);

  useEffect(() => {
    let live = true;
    client.training.listCourses().then(
      courses =>
        live &&
        setName(courses.find(c => c.courseId === courseId)?.name ?? null),
      () => undefined
    );
    client.training.listCourseRoster({ courseId }).then(
      roster => {
        if (!live) return;
        setRows(roster);
        setPicked(new Set());
        setPage(now =>
          Math.min(
            now,
            Math.max(0, Math.ceil(roster.length / ROSTER_PAGE_SIZE) - 1)
          )
        );
        setState('ready');
      },
      (error: unknown) => {
        if (!live) return;
        setFailure(errorKey(error));
        setState('error');
      }
    );
    return () => {
      live = false;
    };
  }, [client, courseId, reload]);

  const refresh = () => {
    setState('loading');
    setReload(n => n + 1);
  };

  const report = (results: RecordResult[], done: string) => {
    const outcome = outcomeOf(results);
    setMessage(
      outcome.reason
        ? {
            tone: 'warning',
            text: plural('courses.roster.notChanged', outcome.failed, {
              reason: t(outcome.reason),
            }),
          }
        : { tone: 'success', text: done }
    );
    refresh();
  };

  const pickedRows = rows.filter(row => picked.has(row.enrollmentId));

  const giveTries = async () => {
    if (picked.size > MAX_PICKED) {
      setMessage({ tone: 'danger', text: t(TOO_MANY_KEY) });
      return;
    }
    setBusy(true);
    setMessage(null);
    try {
      const results = await client.training.grantQuizTries({
        enrollmentIds: [...picked],
      });
      report(
        results,
        plural('courses.roster.triesGiven', pickedRows.length, {
          name: pickedRows[0]?.name ?? '',
        })
      );
    } catch (error: unknown) {
      setMessage({ tone: 'danger', text: t(errorKey(error)) });
    } finally {
      setBusy(false);
    }
  };

  const openResults = () => {
    if (picked.size > MAX_PICKED) {
      setMessage({ tone: 'danger', text: t(TOO_MANY_KEY) });
      return;
    }
    setRecording(pickedRows);
  };

  const toggle = (id: string, on: boolean) =>
    setPicked(now => {
      const next = new Set(now);
      if (on) next.add(id);
      else next.delete(id);
      return next;
    });

  const columns: TableColumn<CourseEnrollmentView>[] = [
    {
      id: 'pick',
      header: t('courses.roster.pick'),
      cell: row => (
        <input
          type="checkbox"
          className="pw-checkbox__input"
          aria-label={t('courses.roster.pickOne', { name: row.name })}
          checked={picked.has(row.enrollmentId)}
          onChange={event => toggle(row.enrollmentId, event.target.checked)}
        />
      ),
    },
    {
      id: 'name',
      header: t('courses.roster.name'),
      cell: row => row.name,
      rowHeader: true,
    },
    {
      id: 'status',
      header: t('courses.roster.status'),
      cell: row => {
        const status = statusOf(row.status);
        return <StatusBadge tone={status.tone} label={t(status.key)} />;
      },
    },
    {
      id: 'score',
      header: t('courses.roster.score'),
      cell: row =>
        row.score == null ? t('courses.roster.none') : formatNumber(row.score),
      align: 'end',
    },
    {
      id: 'tries',
      header: t('courses.roster.tries'),
      cell: row => formatNumber(row.attempts),
      align: 'end',
    },
    {
      id: 'passedOn',
      header: t('courses.roster.passedOn'),
      cell: row =>
        row.passedOn ? formatDate(row.passedOn) : t('courses.roster.none'),
    },
  ];

  const pages = Math.max(1, Math.ceil(rows.length / ROSTER_PAGE_SIZE));
  const passed = rows.filter(row => row.status === 'Passed').length;
  const enroll = (
    <Button
      variant="go"
      icon="invite"
      label={t('courses.roster.enroll')}
      onClick={() => setEnrolling(true)}
    />
  );

  return (
    <Page
      title={name ?? t('courses.roster.title')}
      intro={t('courses.roster.intro')}
      actions={enroll}
    >
      <ButtonLink
        to={COURSES_ROUTE}
        icon="back"
        label={t('courses.roster.back')}
      />
      {message && (
        <Notice
          tone={message.tone}
          role={message.tone === 'danger' ? 'alert' : 'status'}
        >
          {message.text}
        </Notice>
      )}
      {state === 'ready' && (
        <p role="status">
          {t('courses.roster.counts', {
            enrolled: formatNumber(rows.length),
            passed: formatNumber(passed),
          })}
        </p>
      )}
      <div className="pw-courses-pager">
        <span role="status">
          {plural('courses.roster.picked', picked.size)}
        </span>
        <Button
          icon="check"
          label={t('courses.roster.record')}
          disabled={picked.size === 0}
          onClick={openResults}
        />
        <Button
          icon="retry"
          label={t('courses.roster.moreTries')}
          busy={busy}
          busyLabel={t('courses.roster.working')}
          disabled={picked.size === 0}
          onClick={() => void giveTries()}
        />
      </div>
      <Table
        caption={t('courses.roster.caption')}
        columns={columns}
        rows={rows.slice(
          page * ROSTER_PAGE_SIZE,
          (page + 1) * ROSTER_PAGE_SIZE
        )}
        rowKey={row => row.enrollmentId}
        state={state}
        emptyMessage={t('courses.roster.empty')}
        errorMessage={failure ? t(failure) : undefined}
        onRetry={refresh}
      />
      {pages > 1 && (
        <nav
          className="pw-courses-pager"
          aria-label={t('courses.roster.pager')}
        >
          <Button
            icon="back"
            label={t('courses.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('courses.roster.page', { page: page + 1, pages })}
          </span>
          <Button
            icon="next"
            iconPosition="end"
            label={t('courses.list.next')}
            disabled={page >= pages - 1}
            onClick={() => setPage(page + 1)}
          />
        </nav>
      )}
      <EnrollDialog
        client={client}
        courseId={courseId}
        open={enrolling}
        onClose={() => setEnrolling(false)}
        onEnrolled={results => {
          setEnrolling(false);
          report(
            results,
            plural('courses.roster.enrolled', outcomeOf(results).saved)
          );
        }}
      />
      <ResultsDialog
        client={client}
        people={recording}
        onClose={() => setRecording([])}
        onSaved={results => {
          setRecording([]);
          report(
            results,
            plural('courses.roster.recorded', outcomeOf(results).saved)
          );
        }}
      />
    </Page>
  );
}
