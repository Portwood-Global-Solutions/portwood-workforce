import { useEffect, useState } from 'react';
import type { ConsoleClient, CourseView } from '@/api/generated';
import { useI18n } from '@/i18n';
import {
  Button,
  ButtonLink,
  Page,
  Table,
  usePageHelp,
  type TableColumn,
  type TableState,
} from '@/ui';
import { coursePath } from './courseRoster';
import {
  COURSE_WIZARD_HELP,
  DELIVERIES,
  NEW_COURSE_ROUTE,
} from './courseWizard';
import './courses.css';

export const COURSES_PAGE_SIZE = 25;

/** Training (#/training): every course by name, a page at a time. */
export function CoursesScreen({ client }: { client: ConsoleClient }) {
  const { t, formatNumber } = useI18n();
  const [rows, setRows] = useState<CourseView[]>([]);
  const [state, setState] = useState<TableState>('loading');
  const [page, setPage] = useState(0);
  const [attempt, setAttempt] = useState(0);
  usePageHelp(COURSE_WIZARD_HELP);

  useEffect(() => {
    let active = true;
    client.training.listCourses().then(
      found => {
        if (!active) return;
        setRows(
          [...found].sort((a, b) =>
            a.name.localeCompare(b.name, undefined, { sensitivity: 'base' })
          )
        );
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

  const pages = Math.max(1, Math.ceil(rows.length / COURSES_PAGE_SIZE));
  const shown = rows.slice(
    page * COURSES_PAGE_SIZE,
    (page + 1) * COURSES_PAGE_SIZE
  );
  const deliveryName = (course: CourseView) => {
    const found = DELIVERIES.find(d => d.value === course.delivery);
    return found ? t(found.key) : '';
  };
  const columns: TableColumn<CourseView>[] = [
    {
      id: 'name',
      header: t('courses.list.name'),
      cell: c => c.name,
      rowHeader: true,
    },
    {
      id: 'delivery',
      header: t('courses.list.delivery'),
      cell: deliveryName,
    },
    {
      id: 'questions',
      header: t('courses.list.questions'),
      cell: c => formatNumber(c.questionCount),
      align: 'end',
    },
    {
      id: 'enrolled',
      header: t('courses.list.enrolled'),
      cell: c => formatNumber(c.enrolled),
      align: 'end',
    },
    {
      id: 'passed',
      header: t('courses.list.passed'),
      cell: c => formatNumber(c.passed),
      align: 'end',
    },
    {
      id: 'open',
      header: t('courses.list.open'),
      cell: c => (
        <ButtonLink
          to={coursePath(c.courseId)}
          icon="chevron"
          iconPosition="end"
          label={t('courses.list.openCourse', { name: c.name })}
        />
      ),
    },
  ];
  const newCourse = (
    <ButtonLink
      variant="go"
      to={NEW_COURSE_ROUTE}
      icon="add"
      label={t('courses.list.new')}
    />
  );

  return (
    <Page
      title={t('courses.menu.list')}
      intro={t('courses.list.intro')}
      actions={newCourse}
    >
      <Table
        caption={t('courses.list.caption')}
        columns={columns}
        rows={shown}
        rowKey={c => c.courseId}
        state={state}
        emptyMessage={t('courses.list.empty')}
        onRetry={retry}
      />
      {pages > 1 && (
        <nav className="pw-courses-pager" aria-label={t('courses.list.pager')}>
          <Button
            icon="back"
            label={t('courses.list.previous')}
            disabled={page === 0}
            onClick={() => setPage(page - 1)}
          />
          <span role="status">
            {t('courses.list.page', { page: page + 1, pages })}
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
    </Page>
  );
}
